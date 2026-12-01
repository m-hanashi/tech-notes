# API のコンテナのイメージ（#38）。2段階でビルドする。
# 1段目で Go のプログラムを作り、2段目には、できたプログラムだけを載せる（技術メモ/コンテナイメージの基礎.md）。
# 元のイメージは、タグとダイジェストで版を固定する。

# 1段目：ビルド用。CPU の種類（x86 か ARM か）が違っても、ビルドするマシンの上で、作る先に合わせて作る
FROM --platform=$BUILDPLATFORM golang:1.27.4@sha256:5f1b98fa02fe396ebce2a0227a0e08309e11792915b9dd2e1f71053d7e7e6666 AS build
ARG TARGETOS TARGETARCH
WORKDIR /src

# 先に、使う部品の一覧だけを写して取得する。コードだけを変えたときは、この段を作り直さずに済む
COPY go.mod go.sum ./
RUN go mod download

COPY cmd ./cmd
COPY internal ./internal
COPY migrations ./migrations
# CGO_ENABLED=0：C のライブラリを使わず、OS の部品に頼らない1つのファイルにする
# -trimpath：手元のフォルダの名前をプログラムに残さない
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH \
    go build -trimpath -o /out/ ./cmd/api ./cmd/migrate

# 2段目：実行用。distroless はシェルを持たず、CA 証明書と管理者でない利用者（nonroot）だけが入っている（ADR 0003）
FROM gcr.io/distroless/static-debian13:nonroot@sha256:8ce6dd87e9823c5b48dcfb2c8604714ccb351ce59607327bcc4957448da279b5
COPY --from=build /out/api /out/migrate /usr/local/bin/
USER nonroot:nonroot
# ECS では環境変数 PORT を設定せず、既定の 8080 を使う（ポートの対応づけと ALB のヘルスチェックを 8080 にそろえるため）
EXPOSE 8080
# ENTRYPOINT ではなく CMD にする。マイグレーションの単発タスクでは、ECS がコマンドを
# /usr/local/bin/migrate に差し替える。ECS の実行時に差し替えられるのは、コマンドだけのため（仕様書 7.4）
CMD ["/usr/local/bin/api"]
