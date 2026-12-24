# Milestones

The order follows section 15 of the [specification](SPECIFICATION.md). Status by requirement is in [REQUIREMENTS.md](REQUIREMENTS.md).

| # | Milestone | Main requirements | Status |
| --- | --- | --- | --- |
| 1 | Repository and app skeleton | EN, IE-01, IE-05, IE-07, MP-07, PS-02 | Built |
| 2 | Models running on a physical iPhone | MP-01 to MP-05, PF-10 to PF-12 | Built. Measured on a Mac, not yet on an iPhone |
| 3 | Photos | PH, DR, IE-02 to IE-10 | Built |
| 4 | Files | FI, DR-03, DR-04 | Built |
| 5 | Calendar and Gmail | CA, MA | Built. Google not yet tried with a real account |
| 6 | Cross-Thing workflows | XT | Built |
| 7 | Personal intelligence and proactive work | PI, PR | Built |
| 8 | Providers and custom Things | MP-09 to MP-33, CT | Built. ChatGPT in beta |
| 9 | Release hardening | PF, PS, EN-10, EN-11 | Started |

**All built milestones still need [testing by hand](TESTING.md).** Before a release: test on an iPhone with a real library, run Test Speed on more than one iPhone, sign in to ChatGPT and Google with real accounts, try a real Ollama server, publish a privacy policy, and settle the two license questions below.

## External gates

Checked on December 23, 2026 against the linked pages. Recheck before building on them.

### Google — open for testing, closed for release

Sources: [MCP servers](https://developers.google.com/workspace/guides/configure-mcp-servers), [MCP security](https://developers.google.com/workspace/guides/configure-mcp-security), [AI Tools Addendum](https://workspace.google.com/terms/ai-tools/), [user data policy](https://developers.google.com/workspace/workspace-api-user-data-developer-policy), [exemptions](https://support.google.com/cloud/answer/13464323)

- The Addendum says AI tools **must use a Google MCP**. Gmail, Calendar, Drive, Tasks and Contacts have official MCP servers, and the app uses only those. They need the same OAuth client and permissions as the REST APIs, so switching to REST would gain nothing.
- Data may be processed only for active tasks the user authorized. Embeddings and memory indexes are named among the things that can't be kept for more than 30 days, and nothing may be kept after disconnecting. So the app searches live and keeps no index. This replaces the local mail index that MA-04 and MA-05 describe.
- Google data can't be used for training, fine-tuning or evaluation sets.
- The pages don't say whether answers kept in conversations on the device are allowed. The app deletes them after 30 days and on disconnecting.
- The servers were asked for their tools without an account, and tests use replies in that shape. **No real account has signed in.**
- Google's pages disagree about returning to an iOS app through its own URL scheme. The app does it, and a real sign-in will show whether it works.

**To use it now:** make a client for your own account, as described in [ARCHITECTURE.md](ARCHITECTURE.md#setting-up-a-google-client). Google allows this without verification.

**To release it:** make a client for the public, publish a privacy policy that covers this app, and pass Google's verification. Until then, at most 100 people can use an unverified client.

**The security assessment** depends on the permission, not on MCP. Reading Gmail and Drive are restricted permissions. The [Gmail](https://developers.google.com/workspace/gmail/api/auth/scopes) and [Drive](https://developers.google.com/workspace/drive/api/guides/api-specific-auth) pages ask for an assessment "if you store restricted scope data on servers (or transmit)". AI Thing has no server, and results go straight from Google to the iPhone. But Google's [help page](https://support.google.com/cloud/answer/13465431) asks for it every year without that condition, and no page says that apps without a server are exempt. Ask Google during verification. Drive also allows restricted permissions only for certain types of app, such as productivity tools.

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

Decided on December 24, 2026: Google Analytics, whose source is closed, is allowed by [an additional permission](../LICENSE-EXCEPTION.md). It says nothing about the App Store.
