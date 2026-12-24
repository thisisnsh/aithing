# Requirement status

Requirements are defined in the [specification](SPECIFICATION.md). **Any ID not listed here has not been started.** Update this file with every milestone.

- **Done**: works in the app or repository, within what this milestone covers
- **Contract**: rule written and unit tested, but nothing in the app uses it yet
- **Partial**: some of the requirement works, as described

Screens and system permission prompts have no automated tests. The owner tests them by hand.

| ID | Status | Notes |
| --- | --- | --- |
| PH-01 | Partial | Requests access and shows every state. Nothing reads photos yet |
| FI-01 | Partial | Folders can be picked. Nothing reads them yet |
| FI-02 | Partial | Bookmarks are saved, renewed and checked. Unreachable folders are marked |
| CA-01 | Partial | Requests full access and detects add-only access. Nothing reads events yet |
| MA, CA-02, CA-13 | Gated | Shown as not available. See [milestones](MILESTONES.md) |
| XT-05 | Contract | `ApprovalLedger` |
| MP-01, MP-02 | Contract | Roles and capabilities defined. No models |
| MP-06, MP-07, MP-08 | Contract | `ModelRouter` |
| MP-31 | Contract | `DisclosurePolicy` |
| IE-01 | Done | Contract version 1, used by all four built-in Things |
| IE-02, IE-05, IE-07 | Contract | `CapabilityRegistry`, `ApprovalLedger`. No tools registered |
| IE-08 | Contract | Step limit only |
| DR-12 | Partial | File protection, backup exclusion and erase. No index yet |
| UX-01, UX-04 | Partial | Home shows source status and says nothing has been analyzed |
| UX-06, UX-12 | Partial | Ask explains that no model is installed |
| UX-13 | Partial | Things can be turned on or off, and access managed |
| UX-19, UX-20, UX-23 | Done | Everything in onboarding is optional |
| UX-24 | Partial | Denied and limited access lead to Settings |
| PS-01 | Partial | The app has no networking or telemetry code |
| PS-02, PS-03, PS-05, PS-11 | Contract | Tested as pure policy |
| PS-04 | Contract | Off-device environments are not allowed by default |
| PS-09 | Partial | Same as DR-12 |
| PS-14, PS-15 | Contract | `ApprovalLedger`, `Autonomy` |
| EN-01, EN-02, EN-04, EN-05, EN-06, EN-07, EN-12 | Done | |
| EN-03 | Partial | License added. The app has no third-party dependencies. App Store review pending |
| EN-08 | Partial | Model weights are ignored by git. No models to record yet |
| EN-09 | Partial | Policy, routing, schema, approval and storage tests |
| EN-13 | Partial | Builds for the simulator. Not yet run on an iPhone |
| EN-14 | Done | The app states what it can't do yet |
