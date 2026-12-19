# LinePaycheck

**Private, agreement-aware paycheck auditing for linemen.**

LinePaycheck records work facts, applies explicit pay rules, calculates expected pay, and helps reconcile a paystub without sending wage or paystub data to a LinePaycheck backend. The native apps send only anonymous usage statistics (app opens and session length, never pay data) to our own server, on by default and off with one Settings switch; see [ADR 0037](docs/adr/0037-first-party-usage-telemetry.md).

> Internal repository, module, scheme, and bundle identifiers intentionally remain `LinePay` / `com.streamentry.linepay` to preserve technical stability. The shipping product name is **LinePaycheck**.

## Product invariant

> The app may estimate and explain. It must never silently invent a pay rule or present an unverified rule as a legal entitlement.

## Monorepo

```text
apps/
  ios/          Native SwiftUI app, first shipping platform
  android/      Native Kotlin domain/backup; Compose app and runtime gates pending
  web/          Local browser workflow; full native parity/deployment pending
shared/
  contracts/    Platform-neutral schemas and fixtures, not shared runtime code
docs/
  adr/          Architectural decision records
  research/     Source-backed product/technical research
scripts/        Reproducible developer and agent checks
```

We intentionally do **not** share UI or platform runtime code between iOS and Android. What may be shared is the specification: rule schemas, canonical test vectors, fixtures, and behavioral contracts.

## Agentic development

The repository is designed for coding agents that can inspect, implement, build, test, and visually verify mobile work.

Start with:

```bash
bash scripts/agent-context.sh
bash scripts/agent-doctor.sh
```

Then choose the narrowest verification tier that proves the change:

```bash
bash scripts/agent-verify.sh quick   # Swift format + pure payroll-domain tests
bash scripts/agent-verify.sh ios     # full native iOS test/build/privacy gate
bash scripts/agent-verify.sh ui      # native gate + Simulator Maestro smoke suite
```

Agent context is progressively disclosed instead of copied into one giant prompt:

```text
AGENTS.md                     canonical repository contract
nearest AGENTS.md             domain / Maestro / shared-contract boundaries
.github/instructions/         path-specific Copilot/Xcode guidance
.agents/skills/               canonical on-demand workflows
.github/agents/               specialist Copilot agents
.claude/agents/               specialist Claude project agents
.xcodebuildmcp/config.yaml     interactive iOS agent defaults
.mcp.json                     shared project MCP
.codex/config.toml            Codex MCP
.gemini/settings.json         Gemini workspace MCP
```

Optional mobile-agent tools are **XcodeBuildMCP** for interactive build/run/screenshot/accessibility/debug loops and **Maestro** for durable black-box E2E flows. Checked-in scripts and tests remain source of truth, so MCP availability is not required for CI correctness.

See `docs/engineering/agentic-development.md` for the harness architecture and `AGENTS.md` for the operating contract.

## Local iOS development

Install the repository-pinned XcodeGen version if needed:

```bash
XCODEGEN_PREFIX="$HOME/.local" bash scripts/install-xcodegen.sh
export PATH="$HOME/.local/bin:$PATH"
```

Run the native quality gate:

```bash
bash scripts/check-ios.sh
```

Build, install, and run the local Maestro smoke suite:

```bash
bash scripts/test-ios-maestro.sh
```

See `docs/testing/maestro.md` for prerequisites, Simulator commands, selector conventions, flow authoring, and debugging.

## Release and TestFlight

Use the [API release workflow](docs/release/api-and-testflight.md) for authenticated build upload, processing verification, TestFlight distribution, App Review submission, and public-release readback. The workflow separates required approvals from API permissions and keeps release evidence distinct from build success.

## Current sequencing

1. Validate willingness to pay with real linemen.
2. Ship a small, excellent iOS app.
3. Prove retention and discrepancy-detection value.
4. The owner authorized all v2 platforms: continue Android and the local browser client while preserving separate parity/runtime/release gates.

See `AGENTS.md` before making changes.

## Product and documentation

[Documentation map](docs/README.md) · [Business rules](docs/product/business-rules.md) · [Payroll handbook](docs/product/payroll/README.md)

## License and use restrictions

Copyright (c) 2026 RunLumi. All rights reserved.

This repository is **proprietary source code**. No permission is granted to any person or organization outside RunLumi to use, copy, modify, reproduce, distribute, publish, sublicense, sell, host, deploy, execute, reverse engineer, create derivative works from, or otherwise exploit any part of this repository for any purpose without prior written authorization from RunLumi.

Access to or visibility of the source code does **not** grant any license or usage right. See [LICENSE](LICENSE) for the complete terms.

Current platform implementation and checks: [Android](apps/android/README.md), [local browser client](apps/web/README.md), and the [v2 execution ledger](docs/plan/v2-execution.md). These are development evidence, not a new-version release receipt.
