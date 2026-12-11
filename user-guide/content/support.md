---
title: Ask for help safely
linkTitle: Contact support
weight: 200
group: Get help
description: Send a useful problem report without exposing your paycheck or destroying recoverable data.
keywords: [support, help, contact, bug, feedback]
---
## Contact the product’s support channel

Use **Settings → Support** in the app or [LinePaycheck support](https://linepaycheck.com/support). The help site cannot access the local records on your phone or restore them from a LinePaycheck account: there is no such account for core pay data.

For task instructions, see the stable [LinePaycheck User Guide](https://linepaycheck-guide.pages.dev/). It is separate from the support contact route; neither site receives your local work, paystub, or wage records from the app.

If the external support page is temporarily unavailable, preserve your records and retry later. Do not use a public repository issue or an unverified email address to send sensitive pay information.

## Include the useful context

Describe what you were trying to do, the exact action you took, the message or result you saw, and what you expected instead. Include your app version/build when available in **About Paycheck Audit**, your iOS version, and whether the affected period is open or closed.

For a calculation question, explain the rule and comparison basis involved using a redacted or synthetic example. State whether the work log is complete, which gross basis and earnings layout you selected, and which fields remain unconfirmed. A screenshot of a total alone usually does not explain a discrepancy.

For an import problem, describe whether you used Scan, Photo, PDF, or manual entry. For a backup problem, describe the operation and message without attaching the complete file by default.

## Keep sensitive material private

Do not send passwords, payment-card details, Apple account credentials, or unredacted personal identifiers. Remove names, addresses, employee numbers, bank details, and unrelated pay information from screenshots.

A complete backup can contain originals and sensitive structured data. The v2 development build offers optional password protection; unprotected copies remain readable without a password. Protection does not make a backup appropriate to send publicly or routinely to support. Never send the backup password. Share only the minimum source material through an appropriate channel when its need and handling are clear.

## Preserve evidence before troubleshooting

Keep your original paystub and, where possible, a complete verified backup. Do not uninstall or delete a period to demonstrate a bug. If the app reports unreadable records, preserve any offered recovery export before replacing data.

For a question about a contractual entitlement or wages legally owed, use payroll or an appropriately qualified adviser. For Apple-account billing, cancellation, or refund questions, use Apple’s subscription/support controls.

Useful starting points: [Troubleshooting]({{< relref "/troubleshooting" >}}), [understanding results]({{< relref "/audit-results" >}}), and [backup and restore]({{< relref "/backup-and-restore" >}}).

For a v2 portable-transfer issue, also state the exporting client/version, whether the failure occurred before or after the replacement preview, and the exact refusal message. Preserve the unchanged source copy and a complete destination backup when possible. Do not send a transfer or its passphrase by default; password protection does not make it appropriate to publish.
