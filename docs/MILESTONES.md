# Milestones

The order follows section 15 of the [specification](SPECIFICATION.md). Status by requirement is in [REQUIREMENTS.md](REQUIREMENTS.md).

| # | Milestone | Main requirements | Status |
| --- | --- | --- | --- |
| 1 | Repository and app skeleton | EN, IE-01, IE-05, IE-07, MP-07, PS-02 | Built |
| 2 | Models running on a physical iPhone | MP-01 to MP-05, PF-10 to PF-12 | Built. Measured on a Mac, not yet on an iPhone |
| 3 | Photos | PH, DR, IE-02 to IE-10 | Built |
| 4 | Files | FI, DR-03, DR-04 | Built |
| 5 | Calendar and Gmail | CA, MA | Calendar built. Google gated |
| 6 | Cross-Thing workflows | XT | Built |
| 7 | Personal intelligence and proactive work | PI, PR | Built |
| 8 | Providers and custom Things | MP-09 to MP-33, CT | Built. ChatGPT in beta |
| 9 | Release hardening | PF, PS, EN-10, EN-11 | Started |

**All built milestones still need testing by hand.** Before a release: test on an iPhone with a real library, run Test Speed on more than one iPhone, sign in to ChatGPT with a real account, try a real Ollama server, publish a privacy policy, and settle the two license questions below.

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

### ChatGPT plan usage — built, unconfirmed on iOS

Sources: [overview](https://developers.openai.com/siwc/token-sharing-open-source), [inference](https://developers.openai.com/siwc/token-sharing-open-source/models-and-inference), [limitations](https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations), [native mobile](https://developers.openai.com/siwc/native-mobile)

- Plan usage is documented for open-source and locally hosted apps. AI Thing is free and open source. A paid app would need OpenAI's approval.
- The open-source flow uses a callback to `http://127.0.0.1` on the same device. The app listens there while the sign-in page is open. The pages don't say whether this is meant for iOS.
- The listener was checked in the simulator. **No real sign-in has been tried**, so the option is labeled beta.

**To close it:** sign in with a real account on an iPhone.

### Models — running

- EmbeddingGemma 2 and Qwen3.5 0.8B and 2B ran on a Mac with mlx-swift-lm 3.33.0. Qwen3.5 4B is offered but hasn't been run.
- On an M5 Mac, 2B wrote about 90 tokens a second and used at most 2.2 GB, search model included. An iPhone will be slower.
- EmbeddingGemma 2 shows Apache 2.0, while its card links to a Gemma license. Resolve this before a release.

### App Store and GPLv3 — owner decision

GPLv3 and App Store terms are widely considered to conflict. The copyright holder can still publish their own code there. That gets harder with outside contributions or GPL dependencies from others.
