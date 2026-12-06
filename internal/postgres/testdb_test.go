package postgres

import (
	"database/sql"
	"fmt"
	"os"
	"testing"

	"github.com/jackc/pgx/v5/pgconn"
)

// localHosts は、テストが DB を空にしてよいつなぐ先（手元の DB）。
// 安全と分かっているものだけを通す（許可リスト）。Aurora などに向いたまま go test を打っても、データを消さないため（#73）
var localHosts = map[string]bool{"localhost": true, "127.0.0.1": true, "::1": true}

// checkTestDSN は、DB を使うテストを続けてよいかを決める。
// skip が空でなければ、その理由でテストを飛ばす。err があれば、テストを失敗させる。
func checkTestDSN(dsn string, inCI bool) (skip string, err error) {
	if dsn == "" {
		if inCI {
			// CI の設定の書き忘れで、DB のテストが動かないまま通ったことにならないようにする
			return "", fmt.Errorf("CI なのに DATABASE_URL がない")
		}
		return "DATABASE_URL がないので、DB を使うテストを飛ばす", nil
	}
	// 接続に使う pgx と同じ方法で読み解く。自分で切り分けると、判定と実際のつなぐ先がずれるおそれがあるため
	cfg, err := pgconn.ParseConfig(dsn)
	if err != nil {
		return "", fmt.Errorf("DATABASE_URL を読み解けないので、念のため止める：%w", err)
	}
	// 予備の接続先（複数のホストを書いたときの2つ目以降）も確かめる。1つ目につながらないと、pgx は予備につなぐため
	hosts := []string{cfg.Host}
	for _, fb := range cfg.Fallbacks {
		hosts = append(hosts, fb.Host)
	}
	for _, h := range hosts {
		if !localHosts[h] {
			return "", fmt.Errorf("DATABASE_URL が手元の DB（%v のどれか）を指していない（ホスト：%q）。テストは DB を空にするので止める", []string{"localhost", "127.0.0.1", "::1"}, h)
		}
	}
	return "", nil
}

// refuseAurora は、つないだ先が Aurora なら止める。
// SSM のポートフォワーディングなどで、localhost の先が Aurora のこともあるため、DB 自身に聞く（#73）。
// aurora_version 関数は、Aurora の PostgreSQL にだけある
func refuseAurora(t *testing.T, db *sql.DB) {
	t.Helper()
	var isAurora bool
	if err := db.QueryRow(`SELECT to_regproc('aurora_version') IS NOT NULL`).Scan(&isAurora); err != nil {
		t.Fatalf("つないだ先が Aurora かを確かめられないので、念のため止める：%v", err)
	}
	if isAurora {
		t.Fatal("つないだ先が Aurora なので止める。テストは DB を空にする")
	}
}

func TestCheckTestDSN(t *testing.T) {
	const user = "postgres://technotes:technotes@"
	tests := []struct {
		name     string
		dsn      string
		inCI     bool
		wantSkip bool
		wantErr  bool
	}{
		{"1 localhost は続ける", user + "localhost:5432/technotes?sslmode=disable", false, false, false},
		{"2 127.0.0.1 は続ける", user + "127.0.0.1:5432/technotes?sslmode=disable", false, false, false},
		{"3 ::1 は続ける", user + "[::1]:5432/technotes?sslmode=disable", false, false, false},
		{"4 Aurora は止める", user + "tech-notes.cluster-abc123.ap-northeast-1.rds.amazonaws.com:5432/technotes", false, false, true},
		{"5 localhost.example.com は止める", user + "localhost.example.com:5432/technotes", false, false, true},
		{"5b 予備の接続先が Aurora なら止める", user + "localhost,tech-notes.cluster-abc123.ap-northeast-1.rds.amazonaws.com:5432/technotes", false, false, true},
		{"6 読めない文字列は止める", "postgres://technotes:technotes@localhost:notaport/technotes", false, false, true},
		{"7 手元で DATABASE_URL がなければ飛ばす", "", false, true, false},
		{"8 CI で DATABASE_URL がなければ失敗させる", "", true, false, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			skip, err := checkTestDSN(tt.dsn, tt.inCI)
			if (skip != "") != tt.wantSkip {
				t.Errorf("飛ばすか：got %q, want %v", skip, tt.wantSkip)
			}
			if (err != nil) != tt.wantErr {
				t.Errorf("止めるか：got %v, want %v", err, tt.wantErr)
			}
		})
	}
}

// openTestDBGuard は、openTestDB の最初に呼び、続けてよいときだけ DATABASE_URL を返す。
func openTestDBGuard(t *testing.T) string {
	t.Helper()
	dsn := os.Getenv("DATABASE_URL")
	skip, err := checkTestDSN(dsn, os.Getenv("CI") == "true")
	if err != nil {
		t.Fatal(err)
	}
	if skip != "" {
		t.Skip(skip)
	}
	return dsn
}
