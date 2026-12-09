# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## このリポジトリの現状

Tech Notes（AWS 上の小さな Web API を題材にした、個人の技術検証プロジェクト）です。設計（仕様書の第1〜9章）は完了し、段階0（準備）から段階7（SLO と改善）の順に作っています（仕様書 9.1）。ビルド・テスト・検査のコマンドは、段階1（手元で API を作る）と段階2（CI）で決めたものを、下の表に書いています。段階3以降で増えたら足します。

| やること | コマンド |
|---|---|
| テストを動かす | `go test ./...`（DB を使うテストは、`DATABASE_URL` があるときだけ動く。ないときは飛ばす） |
| よくある間違いを検査する | `go vet ./...` |
| CI の検査を手元で動かす | `golangci-lint run ./...`・`go run golang.org/x/vuln/cmd/govulncheck@v1.10.0 ./...`・`go run github.com/zricethezav/gitleaks/v8@v8.30.1 git --no-banner --redact --verbose .`（版と指定は `.github/workflows/ci.yml` にそろえる。golangci-lint は、brew では版を選べないので、`curl -sSfL https://golangci-lint.run/install.sh \| sh -s -- -b $(go env GOPATH)/bin v2.15.0` で版を指定して入れる） |
| Terraform の検査を手元で動かす | `terraform fmt -check -recursive terraform`・`for d in terraform/*/; do terraform -chdir="$d" init -backend=false -input=false && terraform -chdir="$d" validate; done`・Trivy は `.github/workflows/ci.yml` の trivy の手順と同じコマンド（Docker Desktop が要る。手元では git に入れていない `.terraform/` なども読むので、結果が違うときは CI を正とする）。指摘を除外するときは、該当の箇所に理由と `#trivy:ignore:検査のID` を書く |
| API を手元で起動する | `go run ./cmd/api`（ポートは環境変数 `PORT`、既定は 8080。`DATABASE_URL` と `API_KEY` が必要。リクエストには `X-API-Key` ヘッダーにキーを付ける） |
| 手元の PostgreSQL を起動する・止める | `docker compose up -d`・`docker compose down` |
| API のイメージを作る | `docker build -t tech-notes-api:local .` |
| API のイメージを手元で動かす | `docker run --rm -p 8080:8080 -e DATABASE_URL=postgres://technotes:technotes@host.docker.internal:5432/technotes?sslmode=disable -e API_KEY=... tech-notes-api:local`（`host.docker.internal` でコンテナから手元の DB に届くのは、Docker Desktop の場合だけ） |
| マイグレーションを適用する・状態を見る | `go run ./cmd/migrate`・`go run ./cmd/migrate status`（DB の接続の指定は環境変数 `DATABASE_URL`。手元は `postgres://technotes:technotes@localhost:5432/technotes?sslmode=disable`） |

## ファイルの役割

| ファイル | 役割 | 更新のルール |
|---|---|---|
| `仕様書.md` | 正式な仕様。第1〜9章の構成 | 変えるときは利用者と合意してから。変えたら、このファイルの「決定済みの全体像」も合わせて直す |
| `検討メモ.md` | 設計段階の相談の記録 | リポジトリを作ったあとは更新しない。新しい決定は、下の ADR の境目に従って書く |
| `技術メモ/` | 技術の詳しい解説 | 説明が長くなるものはここに書く。増やしてよい。冒頭に「○年○月○日時点の解説」と日付を入れ、その時点の解説として扱う。あとで実際と合わなくなっても、直すのは誤った操作につながるときだけ |
| `docs/命名規則.md` | 名前の規則（ブランチ、コミット、AWS のリソースなど） | 名前を付ける前に見る。新しい種類の名前が必要になったら、先に規則を足す |
| `docs/adr/` | 判断の記録（1つの判断に1ファイル） | 技術の選定と、`未決事項` の Issue を解決した判断だけを書く。名前や進め方の判断は、PR の「判断したこと」と、命名規則・技術メモに書く。「比較した選択肢・決定・理由・引き受ける課題・発展」の形式で書く（検討メモの第8節と同じ形） |
| `docs/verification/` | 完成条件を満たした証跡、各段階にかかった時間 | 段階を終えるときに書く |
| `docs/runbooks/` | アラームごとの対応手順 | アラームを1つ作るたびに1つ書く |
| `docs/postmortems/` | 障害の振り返り | 人を責めない形式で書く |

## 作業の進め方（省略しない）

1つの作業は、必ず次の5つの工程で進める（仕様書 9.3）。急ぐ場合や小さな変更でも、工程を飛ばさない。各工程で何をしているかを利用者に説明する。

1. **Issue**：作業を1つの Issue にし、段階のマイルストーンに入れる。途中で決めることが出てきたら、`未決事項` のラベルを付けた Issue を作る
2. **ブランチ**：main から作業用のブランチを作る。push は利用者が手打ちで行う（初めて使う git のコマンドとオプションは、部分ごとの意味を説明してから打ってもらう。使ったことのあるものは、打つものだけを示す）
3. **PR**：コードを変えたときは、PR を作る前に、利用者が `/code-review` でレビューし、指摘を1件ずつ評価して直すものを決める。ひな形（`.github/pull_request_template.md`）に沿って、`Closes #番号`、変更の内容、判断したことを書く。`/code-review` の指摘をどう扱ったか（直した・受け入れた、とその理由）も「判断したこと」に書く（仕様書 2.9 の証跡）。確認の欄（変わること・なぜ）は、AI が会話で内容を整理し、利用者が理解してから自分で書き写す。マージのあとに apply が要る Terraform の変更は、`Closes` ではなく `Refs #番号` と書き、apply の結果を Issue に書いてから手で閉じる
4. **CI**：結果を確認し、失敗したら原因を調べる
5. **マージ**：利用者が内容を理解したうえで、自分で行う。AI は行わない

文書だけの小さな直し（誤字や古い記述）は、関係する PR に含めてよい。その PR の「変更の内容」に必ず書く。

## 相談の進め方

- 論点は1つずつ扱う。なぜ決める必要があるかを先に説明し、選択肢・お勧め・その理由を示してから、利用者に選んでもらう。
- 定番のやり方で決まる部分は「定番として採用」とまとめ、本当に選ぶ余地がある点だけを質問にする。
- 機能を組み合わせたときの穴に注意する。決定のたびに「A のあとに B が起きたら？」を時間の順に追って確かめる（第7章で、切り戻しと起動時の追いつきの組み合わせに穴が見つかった）。
- 安全装置を試すときは、試したい条件だけが当てはまる状況を作る。段階0では、PR の先頭のコミットで直接の push を試したため、別の例外の条件を満たしてしまった。

## 仕様書の書き方

- 個人の技術検証プロジェクトであることを正直に書く。架空の業務課題や利用者は作らない。
- 目標と手段を分ける。完成条件には「何を達成するか」を書く。決定済みの技術は名前を書いてよい。未決定の技術は「（例：○○）」と書く。
- 読み手は企業のエンジニアと採用担当者。転職活動のような書き方はしない。
- 図は Mermaid で書く。

## 日本語の整え方

- 文書（仕様書・技術メモ・ADR など）、Issue の本文、PR の説明は、書いたら natural-japanese のスキル（[coji/natural-japanese](https://github.com/coji/natural-japanese)、プラグインで導入）のクイックモードで整えてから記録する。
- コミットメッセージや題名のような1行は、検査にかけず、同じ考え方で書く。
- スキルが使えないときは、そのことを利用者に伝えてから進める。

## 決定済みの全体像（詳細は仕様書の第4〜8章）

- AWS 東京リージョン。Go の API を ECS on Fargate で動かし、Aurora Serverless v2（PostgreSQL、自動休止）に保存する。AI 要約は Bedrock の Converse API。要約は初めて頼まれたときに生成して DB に保存し、2回目以降は保存したものを返す（AI の出力は、ほかのデータの変更や処理の判断に使わない）。
- AI 駆動開発にも完成条件がある（仕様書 2.9）。AI が書いた変更はすべて PR とレビューを通し、危険な操作は権限設定で禁止し、人の判断を PR と ADR に残す。
- Terraform は3つに分ける。準備用（state の S3 バケット、AWS Budgets）、常設層（VPC・Aurora・ECR・ECS クラスター・IAM・Route 53・SNS・ログの保存先など）、起動層（ALB・NAT Gateway と EIP・NAT への経路・API の DNS レコード・ECS サービス・アラーム・ダッシュボード。時間で料金がかかるものと、それに付随するもの。ADR 0005）。層の間の値は SSM パラメータストアで受け渡す。
- 起動層は GitHub Actions で作成・削除する。自動停止は30分ごとの定期実行で、タグの付いた NAT Gateway と ALB の作成時刻から3時間を過ぎたら削除する。
- デプロイは CD が ECS を直接更新する（リポジトリのひな形からタスク定義を登録 → ECS の単発タスクでマイグレーション → 切り替え）。SSM パラメータストアに、「最後に正常に動いたバージョン」（コミット ID とタスク定義）と「取り消したバージョン」の2つを記録する。起動層の作成、起動時の追いつき、切り戻しは、どれもこの2つの記録で動く。
- 常設層の apply は利用者が手元で行う。CI の書き込み用ロールは、main ブランチで動くワークフローからだけ使え、起動層・ECR・ECS の範囲に限る。
- 監視：API のタスクに ADOT Collector をサイドカーとして同居させ、トレースを X-Ray、メトリクスを CloudWatch に送る。ログは JSON で標準出力に出し、Collector を通さない。SLO は起動1回ごとに評価する。アラームは SNS からメールで通知する。
- DNS：m-hanashi.com は Cloudflare で管理し、tech-notes.m-hanashi.com だけを Route 53 に委任する。API は api.tech-notes.m-hanashi.com。

## 守ること

- **Cloudflare の設定には触れない。**
- AWS・GitHub・手元の環境を変更する操作は、実行前に内容・影響の範囲・戻し方を示して利用者の承認を得る。`terraform apply`・`terraform destroy`・PR のマージ・`git push`（すべて）・ワークフローの手動実行（すべて）・リポジトリの削除と設定変更は、AI が行わない（仕様書 6.3。`.claude/settings.json` の権限設定で禁止している。考え方は `技術メモ/Claude Codeの権限設定.md`）。
- AWS CLI は、手元の管理用プロファイル（`aws login` による一時的な認証情報。プロファイル名は公開しないため `CLAUDE.local.md` に書く）を使う。Terraform のコードにはプロファイル名を書かず、手元では `AWS_PROFILE` で指定する。
- 料金が発生する操作（AWS のリソースの作成、Bedrock の呼び出し、負荷試験など）は、実行前に概算と止め方を示して承認を得る。予算の通知が届いたときや、見積もりを超えそうなときは、作業を止めて相談する。
- Claude Code の利用枠は AI からは確認できないため、利用者が `/usage` で確認する。追加の料金が発生する機能（例：`/code-review ultra`）や、多数のサブエージェントを使う作業は、事前に承認を得る。利用枠が上限に近いと伝えられたら、区切りのよいところで止め、状態を記録する。
- このリポジトリは公開リポジトリとして運用する。アカウント ID、プロファイル名、アカウントの状態などは、ファイルにもコミットにも書かない。アカウント ID は CI の設定値で渡す。
- コードを書き始めたら：
  - Go のコードは AI が書く。利用者は、実装の前にテストケース（この入力なら何が返るべきか）を挙げる（AI が候補を示し、利用者が選択式で選ぶ）。境目の値やほかのものの不調のように、結果が自明でないテストだけ、実行する前に利用者が結果を予想し、外れたら理由を一緒に考える。
  - PR は200行以内を目安にする。利用者が読み切れる量にするため。
  - マイグレーションは追加だけにする（1つ前のバージョンでも動く形）。削除や名前の変更は、Expand / Contract で複数回のデプロイに分ける。
  - GitHub Actions の外部の部品は、コミット ID で指定する。
  - AI が関わったコミットには Co-Authored-By を付ける。PR の説明には、判断したことを書く。
