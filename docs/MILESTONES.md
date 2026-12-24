# Milestones

The order follows section 15 of the [specification](SPECIFICATION.md). Status by requirement is in [REQUIREMENTS.md](REQUIREMENTS.md).

| # | Milestone | Main requirements | Status |
| --- | --- | --- | --- |
| 1 | Repository and app skeleton | EN, IE-01, IE-05, IE-07, MP-07, PS-02 | Built. Manual UI testing pending |
| 2 | Models running on a physical iPhone | MP-01 to MP-05, PF-10 to PF-12 | Not started |
| 3 | Photos | PH, DR, IE-02 to IE-10 | Not started |
| 4 | Files | FI, DR-03, DR-04 | Not started |
| 5 | Calendar and Gmail | CA, MA | Not started. Google parts gated |
| 6 | Cross-Thing workflows | XT | Not started |
| 7 | Personal intelligence and proactive work | PI, PR | Not started |
| 8 | Providers and custom Things | MP-09 to MP-33, CT | Not started. ChatGPT gated |
| 9 | Release hardening | PF, PS, EN-10, EN-11 | Not started |

## External gates

Checked on December 23, 2026 against the linked pages. Recheck before building on them.

### Google: Gmail and Google Calendar — closed

Sources: [AI Tools Addendum](https://workspace.google.com/terms/ai-tools/), [user data policy](https://developers.google.com/workspace/workspace-api-user-data-developer-policy), [Gmail scopes](https://developers.google.com/workspace/gmail/api/auth/scopes)

- The Addendum says a tool driven by an AI model, or one that systematically retrieves user data to index, embed or query it, **must use a Google MCP**. We found no exception for on-device processing. Reading Gmail through the REST API and indexing it locally, as MA-04 and MA-05 might suggest, appears not to be allowed.
- Vector embeddings and memory indexes are named in the Addendum's definition of Google Technical Information, which can't be kept for more than 30 days. Nothing may be kept after disconnecting.
- Every Gmail scope that reads the mailbox is restricted. That means verification, and possibly a periodic third-party security assessment. The pages tie the assessment to storing or sending data on servers, but don't clearly exempt device-only apps.
- Google data can't be used for training, fine-tuning or evaluation sets.
- The page we read shows "Last modified: December 21, 2026" and no effective date. The specification says February 1, 2027.

**To open it:** confirm with Google which MCP an iOS app may use, whether device-only processing needs an assessment, and whether a local index of mail is permitted. Until then `ReleaseGate.googleWorkspace` keeps both sources off.

### ChatGPT plan usage — looks possible, unconfirmed

Sources: [overview](https://developers.openai.com/siwc/token-sharing-open-source), [inference](https://developers.openai.com/siwc/token-sharing-open-source/models-and-inference), [limitations](https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations), [native mobile](https://developers.openai.com/siwc/native-mobile)

- Plan usage is documented for open-source and locally hosted apps. Paid or remotely hosted apps must fill in an interest form, so **pricing affects eligibility**.
- Native sign-in on iOS is documented, using the system browser and an HTTPS callback through a Universal Link. That needs an `apple-app-site-association` file on a domain we control, such as aithing.dev.
- The open-source flow describes a loopback callback, while the native guide describes Universal Links. The pages don't say the two can be combined on iOS.
- Requests must stream and set `store: false`. Web search is supported, subject to the model and account.

**To open it:** confirm that the open-source flow accepts a Universal Link callback on iOS, and decide on pricing.

### Model runtime — ready to prototype

- mlx-swift-lm 3.33.0 lists EmbeddingGemma 2, including multimodal embeddings, and its release notes mention Qwen3.5 changes. Neither has been run here.
- LiteRT-LM lists EmbeddingGemma 2 with iOS results, but its Swift support is an early preview.
- EmbeddingGemma 2 shows Apache 2.0, while its card links to a Gemma license. Resolve this before shipping it. Its card also warns against float16.
- Qwen3.5-2B is Apache 2.0 and accepts images, so it may cover the vision role too.

### App Store and GPLv3 — owner decision

GPLv3 and App Store terms are widely considered to conflict. The copyright holder can still publish their own code there. That gets harder with outside contributions or GPL dependencies from others.
