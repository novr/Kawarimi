日本語 | [English](README.md)

# Kawarimi（代わり身）

OpenAPI から **Kawarimi**（`ClientTransport` モック）・**KawarimiHandler**（`APIProtocol` のデフォルト実装）・**KawarimiSpec** をビルド時に生成する SwiftPM Build Tool Plugin。

Types / Client / Server は [swift-openapi-generator](https://github.com/apple/swift-openapi-generator) の公式プラグインで生成する。

同じターゲットで **OpenAPIGenerator** と **KawarimiPlugin** を併用する。対応: `swift-openapi-generator 1.14.4+`、OpenAPIKit `6.1.0+`。

API ターゲットには **`openapi.yaml` / `openapi.yml` / `openapi.json` のいずれか 1 本**と、**`openapi-generator-config.yaml` / `openapi-generator-config.yml` のいずれか 1 本**を置く（OpenAPIGenerator と同じ。それぞれ複数不可）。

Kawarimi（モック）は `Client` に transport として渡す。生成コードは `Client.swift` に依存しない。

## ドキュメント

| | |
| --- | --- |
| **[docs/ja/README.md](docs/ja/README.md)** | ガイド一覧 |
| [Roadmap.md](Roadmap.md) | プロジェクトのゴール（未来の方向）。バックログは GitHub Issues、リリースは CHANGELOG |
| [CHANGELOG.md](CHANGELOG.md) | リリース・破壊的変更（SemVer） |
| [導入・統合](docs/ja/integration.md) | SwiftPM、OpenAPI の配置、設定、テスト、Skills、KawarimiValidate |
| [ユーザー向け Skills](skills/kawarimi-user-mock-and-scenario-format/SKILL.md) | エージェント向け mock/シナリオ JSON SSOT — ランタイム契約とのずれを防ぐ |
| [Spy Skill](skills/kawarimi-user-spy-request-history/SKILL.md) | `GET` / `DELETE …/__kawarimi/requests` の呼び出し契約 |
| [ダイナミックモック（Henge）](docs/ja/henge.md) | ランタイムモック、`__kawarimi` API、Vapor、シナリオランタイム |
| [モック JSON の決め方](docs/ja/mock-json.md) | 埋め込みモック JSON の優先順位 |

## SwiftPM プロダクト

| プロダクト | 用途（なぜ必要か） |
| --- | --- |
| **Kawarimi** | OpenAPI コード生成 CLI（プラグインと同じ入口） |
| **KawarimiValidate** | ランタイムでは warning のみの構造問題を、マージ前に CI で落とす — macOS: `brew install novr/taps/kawarimi-validate` |
| **KawarimiCore** | 共有モデル、`KawarimiConfigStore`、`KawarimiAPIClient`、シナリオ resolver |
| **KawarimiServer** | Henge UI に依存しないサーバ側動的モック |
| **KawarimiClient** | 生成 OpenAPI クライアント向けシナリオヘッダー state（`KawarimiClientOrchestrationMiddleware`）と、未マッチを `next` するインプロセス override middleware（`KawarimiOverrideMiddleware`） |
| **KawarimiStub** | 生成 OpenAPI クライアント向けインプロセス Stub middleware（ネットワークなし） |
| **KawarimiHenge** | SwiftUI 管理 UI（macOS） |

詳細: [導入・統合](docs/ja/integration.md)、[Henge](docs/ja/henge.md)。

**English:** [docs/README.md](docs/README.md)

## KawarimiHandler — witness 形（`on…` クロージャ）

`KawarimiHandler.swift` は operation ごとに `on...` クロージャを 1 つ生成し、同名の `APIProtocol` メソッドはそのクロージャへ委譲する（例: `getGreeting` → `onGetGreeting`）。

```swift
var handler = KawarimiHandler()
handler.onGetGreeting = { input in
    .ok(.init(body: .json(/* 任意のペイロード */)))
}
```

型は `@Sendable (Operations.….Input) async throws -> Operations.….Output` です。

`on…` と委譲メソッドの可視性は `openapi-generator-config.yaml` の `accessModifier`（`public` / `package` / `internal`、省略時 `public`）に合わせる。別ターゲットから API ターゲットを import する場合は `accessModifier: package` か `public` を使う。

デフォルトのスタブ本文は、スキーマから **`.json(...)` のリテラル式**が書けるときはそれを優先し、難しい場合は **`Kawarimi` トランスポートモックと同じ合成 JSON を `JSONDecoder` でデコード**する（[モック JSON の決め方](docs/ja/mock-json.md) の「KawarimiHandler のデフォルトスタブ」）。
**`handlerStubPolicy`** は `kawarimi-generator-config.yaml` で指定（[導入・統合](docs/ja/integration.md)）。

## 型保証されたオーバーライド投入

`kawarimi.json` の手書きを避けたい場合、`MockOverride.json(...)` や `kawarimi-generator-config.yaml` の `generateTypedOverrides: true` で生成される `KawarimiSpec.Overrides` からコンパイル保証された `MockOverride` を組み立てられます。`KawarimiConfigStore(overrides:)` への直接投入と、`KawarimiConfig(overrides:).write(to:)` による `kawarimi.json` 書き出しの両方に対応します（[Henge](docs/ja/henge.md)）。

`KawarimiScenarioBundle.sequence` / `build` は、その override から `kawarimi-scenarios.json` の case（`rowId` と endpoint）を作ります。`write(configURL:scenariosURL:)` で両ファイルを書き出せ、同じ値を `KawarimiConfigStore(overrides:scenarios:)` に渡せます。

## サンプルプロジェクト

**DemoPackage**（SwiftPM + Vapor **DemoServer**）と **DemoApp**（SwiftUI）: [**Example/README_JA.md**](Example/README_JA.md) · [**Example/README.md**](Example/README.md)（構成、コマンド、スクリーンショット、セキュリティ注意）。

## 要件（要約）

Swift **6.2+**。詳細は [docs/ja/integration.md#要件ツールチェーン](docs/ja/integration.md#要件ツールチェーン)。**`Example/`** は macOS 14+。ライブラリは iOS 17+ も宣言。
