# 導入・統合

[swift-openapi-generator](https://github.com/apple/swift-openapi-generator) と併用して Kawarimi を Swift パッケージに追加する手順です。

## 導入パターン

### 簡易

- **`openapi.yaml` / `openapi.yml` / `openapi.json` のいずれか 1 本**を置いたライブラリターゲット（例: `MyAPI`）に **OpenAPIGenerator** と **KawarimiPlugin** を付ける。ビルドで Types / Client / Server / Kawarimi 系が**同一モジュール**に生成される。
- **クライアントアプリ**は `MyAPI` のみ依存。**サーバ**（例: Vapor）は `MyAPI` に加え **Vapor**、Henge 用なら **KawarimiCore** とルート配線（[Example README_JA.md](../../Example/README_JA.md)）。
- **利点:** `Package.swift` が最小で、設定も一箇所。**注意:** アプリが Server を呼ばなくても、**生成された Server ソースは同じモジュールに含まれる**。バイナリ肥大やレイヤ境界は、分割するまで緩い。

### 推奨

- **ターゲットあたり OpenAPI 仕様は 1 本**（`openapi.yaml` / `openapi.yml` / `openapi.json` のいずれか）にし、**クライアント用とサーバ用でジェネレータの切り方を分ける**（ターゲットを分け、`openapi-generator-config.yaml` を用途別にするなど）。**アプリ向け**は Types + Client（必要なら Kawarimi／モック）、**サーバ向け**は Types + Server。**同じ Types を 2 モジュールに二重生成しない**よう、[swift-openapi-generator の設定](https://github.com/apple/swift-openapi-generator#configuration)に沿って構成する。
- **KawarimiPlugin** は、その仕様を持つターゲットに付ける。
- **利点:** 依存関係と成果物の境界が明確。**注意:** ターゲットや設定が増える。**CI でクライアント側・サーバ側の両方をビルド**する。

## 1. 依存とプラグイン

更新時は **[CHANGELOG.md](../../CHANGELOG.md)** を参照。

**3.x → 4.0.0**（破壊的 — Validate Status API）:

1. pin を **`from: "4.0.0"`** に上げる。
2. **`KawarimiScenarioFileValidation.Status`**: `.warnings([String])` を `.issues(errors:warnings:)` に置き換える（`case .warnings(let messages)` → `case .issues(_, let warnings)`、または両配列を参照）。
3. 任意: `kawarimi-validate` に `--spec-snapshot` を渡して生成 Spec 突合 — [skills/kawarimi-user-mock-and-scenario-format/validation.md](../../skills/kawarimi-user-mock-and-scenario-format/validation.md)。
4. **[CHANGELOG.md](../../CHANGELOG.md)** の **4.0.0** を参照。

**2.7.0 → 3.0.0**（破壊的 — admin ミューテーション）:

1. pin を **`from: "3.0.0"`** に上げる。
2. **カスタム admin サーバー**:
   - **`POST …/__kawarimi/reload`**: **`204`** ではなく JSON overrides + **`X-Kawarimi-Reload`** で **`200`**。**`reloadFromDisk()`** 後に **`store.overrides()`** をエンコード。
   - **`POST …/__kawarimi/configure`** / **`remove`** / **`reset`**: 空 **`200`** ではなく **`GET …/status` 同型** JSON で **`200`**。ミューテーション後に **`store.overrides()`** をエンコード。
3. **`KawarimiAPIClient`**: **`reload()`** は **`KawarimiConfigReloadResponse`**；**`configure`** / **`removeOverride`** / **`reset`** は **`Void`** ではなく **`[MockOverride]`** ([#147](https://github.com/novr/Kawarimi/issues/147))。

**2.6.0 → 2.7.0**（追加のみ）:

1. pin を **`from: "2.7.0"`** に上げる。
2. **サーバー**: **`KawarimiConfigStore`** 作成後に任意で **`await store.startFileWatchIfEnabled()`**（**`KAWARIMI_CONFIG_WATCH=0`** で無効）。
3. **サーバー**: 任意で **`KawarimiAdminRoute`** / **`KawarimiAdminSpecWire.validate`** で管理ルートを揃える — [henge.md](henge.md)、[Example/README.md](../Example/README.md)。
4. **[CHANGELOG.md](../../CHANGELOG.md)** の **2.7.0** を参照。

**2.5.0 → 2.6.0**（破壊的 — Henge SSoT + Del）:

1. pin を **`from: "2.6.0"`** に上げる。
2. **Henge**: **`KawarimiConfigView(client:)`** のみ — **`KawarimiConfigView(client:specType:)`** は削除。**`KawarimiAPIClient(baseURL:)`** を渡す（管理 API の **`…/__kawarimi/*`** に届く URL）。spec は **`GET …/__kawarimi/spec`**（**`HengeSpecSnapshot`**）で取得。Henge 専用ターゲットから生成 **`SpecResponse`** 依存を外せる ([#120](https://github.com/novr/Kawarimi/issues/120))。
3. **Del**: 保存行あり → 1 回で **`remove`**。モックを止めつつ **`kawarimi.json` に行を残す**ときは **無効チップ + Save**（**Del ではない**）。
4. **[CHANGELOG.md](../../CHANGELOG.md)** の **2.6.0** を参照。

**2.4.0 → 2.5.0**（追加のみ）:

1. pin を **`from: "2.5.0"`** に上げる。
2. **`SpecEndpointProviding`** や **`SpecResponse`** を使う場合は **`KawarimiSpec.swift` を再生成** — エンドポイントに任意の **`parameters`**（path / query / header）が載る場合がある ([#74](https://github.com/novr/Kawarimi/issues/74), [#123](https://github.com/novr/Kawarimi/pull/123))。
3. **Henge** はエンドポイント詳細カラムに read-only の **PARAMETERS** と **REQUEST BODY**（`requestBodies`）を表示する。
4. クライアントのみ、またはプロセス内 **`Kawarimi()`** だけの利用者は、spec エンドポイントや生成 **`KawarimiSpec`** の形に依存しない限り変更不要。CHANGELOG の **2.5.0** を参照。

**2.0.5 → 2.1.0**（追加のみ）:

1. pin を **`from: "2.1.0"`** に上げる。
2. サーバ: **KawarimiServer** と **`registerHandlers(middlewares:)`** の **`KawarimiServerMiddleware`** — [henge.md](henge.md)、[Example/README_JA.md](../../Example/README_JA.md)。
3. 旧 Example の Vapor グローバルインターセプタで operation モックしている場合は削除。
4. OpenAPI 再生成後に再ビルドし、**`responseMap`** と **`KawarimiSpec`** を揃える。

**2.1.0 → 2.2.0**（追加のみ）:

1. pin を **`from: "2.2.0"`** に上げる。
2. 任意の **`delayMs`**、任意の **`POST …/__kawarimi/reload`** / **`KawarimiConfigStore.reloadFromDisk()`**。
3. 独自 Henge UI: **`primaryEnabledOverrideForOperation`** / **`matchingEnabledOverridesForOperation`** ([#78](https://github.com/novr/Kawarimi/issues/78))。

**2.2.2 → 2.3.0**（追加のみ）:

1. pin を **`from: "2.3.0"`** に上げる。
2. **`SpecEndpointProviding`** や **`SpecResponse`** を使う場合は **`KawarimiSpec.swift` を再生成** — エンドポイントに任意の **`security`** が付き、OpenAPI に定義があるとき **`GET …/__kawarimi/spec`** の **`securitySchemes`** に載る ([#102](https://github.com/novr/Kawarimi/pull/102))。
3. **Henge** は詳細カラムで **`securitySchemes`** とエンドポイントごとの effective **`security`** を **表示のみ** ([#108](https://github.com/novr/Kawarimi/issues/108))。oauth2 の flow URL は未展開。
4. クライアントのみ、またはプロセス内 **`Kawarimi()`** だけの利用者は、spec エンドポイントや生成 **`KawarimiSpec`** の形に依存しない限り変更不要。CHANGELOG の **2.3.0** を参照。

SwiftPM プロダクト:

- **Kawarimi** — OpenAPI コード生成 CLI（Build Tool Plugin が起動）。
- **KawarimiValidate** — 構造的 mock/scenario JSON チェック — [skills/kawarimi-user-mock-and-scenario-format/SKILL.md](../../skills/kawarimi-user-mock-and-scenario-format/SKILL.md)。
- **KawarimiCore** — ランタイム（`MockOverride`、`KawarimiConfigStore`、`KawarimiAPIClient` など）。
- **KawarimiJutsu** — ジェネレータ API（CLI・テスト向け、OpenAPIKit 依存）。
- **KawarimiHenge** — SwiftUI 管理 UI — [henge.md](henge.md)。
- **KawarimiServer** — サーバ動的モック — [henge.md](henge.md)。
- **KawarimiClient** — クライアントのシナリオオーケストレーション（`KawarimiClientOrchestrationMiddleware`）および未マッチを `next` するインプロセス override middleware（`KawarimiOverrideMiddleware`） — [henge.md](henge.md#client-override-kawarimioverridemiddleware)。
- **KawarimiStub** — クライアントのインプロセス Stub middleware（`KawarimiStubMiddleware`） — [henge.md](henge.md#client-stub-kawarimistubmiddleware)。

### KawarimiValidate バイナリ

**macOS（推奨）:** [novr/homebrew-taps](https://github.com/novr/homebrew-taps) から:

```bash
brew install novr/taps/kawarimi-validate
kawarimi-validate --config path/to/kawarimi.json --scenarios path/to/kawarimi-scenarios.json
```

生成 Spec との突合（任意）— `HengeSpecSnapshot` 互換 JSON（ホストの `SpecResponse` の encode 結果や `GET …/__kawarimi/spec` の bytes）を渡す:

```bash
kawarimi-validate --config path/to/kawarimi.json \
  --scenarios path/to/kawarimi-scenarios.json \
  --spec-snapshot path/to/spec.json
```

突合では override の `path` / `method` が snapshot に存在する必要がある。非空のカスタム `body` が無い場合は、さらに `statusCode` と `exampleId` が spec のレスポンス行（ランタイムの `responseMap`）と一致すること。空の `--spec-snapshot` は exit `2`。

Example CI: `swift build --product DemoSpecWireExport` → wire JSON 出力 → `--spec-snapshot` で validate（`Example/DemoPackage` の `DemoSpecWireExport`）。

Release 成果物: [GitHub Releases](https://github.com/novr/Kawarimi/releases) の `kawarimi-validate_{version}_darwin.tar.gz`。

**Linux CI:** 従来どおり `dependencies` に Kawarimi を載せたうえで `swift run KawarimiValidate`（[skills/kawarimi-user-mock-and-scenario-format/SKILL.md](../../skills/kawarimi-user-mock-and-scenario-format/SKILL.md)）。

**KawarimiSpec.swift** を置くターゲットは **`KawarimiCore`** と **`HTTPTypes`** を**直接**依存に書く。

```swift
dependencies: [
    .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.0.0"),
    .package(url: "https://github.com/apple/swift-openapi-generator", from: "1.14.4"),
    .package(url: "https://github.com/apple/swift-http-types.git", from: "1.0.0"),
    .package(url: "https://github.com/novr/Kawarimi.git", from: "4.0.0"),
],
targets: [
    .target(
        name: "MyAPI",
        dependencies: [
            .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
            .product(name: "HTTPTypes", package: "swift-http-types"),
            .product(name: "KawarimiCore", package: "Kawarimi"),
        ],
        plugins: [
            .plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator"),
            .plugin(name: "KawarimiPlugin", package: "Kawarimi"),
        ]
    ),
]
```

ダイナミックモック用 SwiftUI には **KawarimiHenge**、`KawarimiAPIClient` には **KawarimiCore**、サーバ実行時オーバーライドには **KawarimiServer**、生成 OpenAPI クライアントの複数ステップシナリオヘッダーには **KawarimiClient**、生成 OpenAPI クライアントのインプロセス Stub には **KawarimiStub** を追加（[henge.md](henge.md)）。`KawarimiConfigStore` 作成後に `await store.startFileWatchIfEnabled()` を呼ぶと、ディスク上の **`kawarimi.json`** と **`kawarimi-scenarios.json`** の保存が再起動なしで反映される（`KAWARIMI_CONFIG_WATCH=0` で無効）。シナリオファイルのパスは **`KAWARIMI_SCENARIOS_CONFIG`**（または init `scenariosPath:`）で上書きできる。

### mock / シナリオ JSON（エージェント向け）

著者向けルール・検証: [skills/kawarimi-user-mock-and-scenario-format/SKILL.md](../../skills/kawarimi-user-mock-and-scenario-format/SKILL.md)。ランタイム: [henge.md](henge.md)。

[skills CLI](https://github.com/vercel-labs/skills) でインストール: `npx skills add novr/Kawarimi --skill kawarimi-user-mock-and-scenario-format -y`（常時利用は `-g`）。一覧: `npx skills add novr/Kawarimi --list`。

### 管理ルート segment と spec wire 検証

**`__kawarimi`** は **`KawarimiAdminHTTPHandler`** で配線し、パス規則を **`KawarimiAdminRoute`** に集約する（フレームワークごとのコピーを避ける）。Vapor: [Example `KawarimiAdminVaporMiddleware.swift`](../Example/DemoPackage/Sources/DemoServer/KawarimiAdminVaporMiddleware.swift)。起動時に **`KawarimiAdminSpecWire.validate(_:)`** で `GET …/spec` の Henge 互換を fail-fast 確認 — [Example `main.swift`](../Example/DemoPackage/Sources/DemoServer/main.swift)。任意の Spy 履歴は、同じ **`KawarimiRequestHistoryStore`** を admin handler と **`KawarimiServerMiddleware`** の両方へ渡す（[henge.md — Spy リクエスト履歴](henge.md#spy-request-history)）。

## 2. OpenAPI の置き場所

**Swift ターゲットルート**（[swift-openapi-generator](https://github.com/apple/swift-openapi-generator) と同じ）に **`openapi.yaml`** / **`openapi.yml`** / **`openapi.json` のいずれか 1 本**。**KawarimiPlugin** は **`sourceFiles`** から選び、ディレクトリは走査しない。生成物: Types/Client/Server（OpenAPIGenerator）、Kawarimi/KawarimiHandler/KawarimiSpec（KawarimiPlugin）。

## 3. ジェネレータ設定（必須）

OpenAPI と同じディレクトリに **`openapi-generator-config.yaml`** または **`.yml` を 1 つ**（[設定](https://github.com/apple/swift-openapi-generator#configuration)）。Kawarimi は **`namingStrategy`** と **`accessModifier`** を読み、`Kawarimi` / `KawarimiHandler` / `KawarimiSpec` の宣言と import は `accessModifier` に従う。

任意の **`kawarimi-generator-config.yaml`**（高々 1 本）: **`handlerStubPolicy`**、`generateKawarimi` / `generateHandler` / `generateSpec`（省略時 `true`、いずれか 1 つは必須）、**`generateTypedOverrides`**（省略時 `false`、`generateSpec: true` かつ `Types.swift` 併用時に `KawarimiSpec.Overrides` を生成）。プラグインは **`sourceFiles`**、CLI は仕様パスのディレクトリ。

**`SpecEndpointProviding`** 利用時はアップグレード後に **`KawarimiSpec.swift` を再生成**。エンドポイントの **`tags`**、**`parameters`**、**`requestBodies`** は OpenAPI どおり（無いとき `nil`）。parameters は path-item と operation をマージ（operation 優先）。cookie と content 形式の parameter は生成 spec に含めません。**`requestBodies`** は **`application/json`** のみ（named `examples` があれば全件、なければ合成デフォルト 1 行）。multipart・未解決 `$ref`・非 JSON は含めません。

## 4. テストでモックを使う

```swift
let client = Client(serverURL: url, transport: Kawarimi())
let response = try await client.getGreeting(...)
```

<a id="要件ツールチェーン"></a>

## 要件・ツールチェーン

- Swift **6.2+**（`Package.swift`）。**KawarimiPlugin** は `-parse-as-library`（`unsafeFlags`）。**6.1** の SwiftPM は依存グラフを拒否することがある。
- **`Example/`**: macOS 14+。ライブラリは **iOS 17+** も宣言。
- **`handlerStubPolicy`**: `throw` はスタブ不能 operation があると生成失敗、`fatalError` は生成継続・実行時失敗（[mock-json.md](mock-json.md)）。
