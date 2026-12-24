# AI Thing: Private & Local Intelligence
## Version 1 — Product and Engineering Specification

**Status:** Agreed product direction; implementation not started  
**Target platform:** Native iOS  
**License:** GPL-3.0 (GPLv3)  
**Date:** December 23, 2026

This is the source-of-truth specification for an AI coding agent implementing AI Thing V1. It consolidates the agreed product direction, functional requirements, architectural requirements, privacy constraints, and acceptance criteria. Requirements are written as implementation targets, not claims that features already exist.

---

## 1. Product definition

AI Thing is a private, local-first personal intelligence application. It understands, organizes, retrieves, and helps users act on their authorized digital information.

The product is not a collection of independent utility apps, a photo cleaner, a general-purpose media generator, or merely a chatbot. Specialized services called **Things** cooperate through a common intelligence engine. Users ordinarily interact with one unified experience rather than manually visiting each Thing.

The original desktop AI Thing supported multiple models, custom tools, and cooperation between models. V1 brings that philosophy to iOS with a practical personal-data focus.

### 1.1 Product principles

- [ ] No mandatory AI Thing account, registration, or central personal-data server.
- [ ] On-device intelligence is the default; user-owned self-hosted intelligence is also a primary option.
- [ ] Optional cloud models are supported, including dedicated ChatGPT subscription integration where eligible, but never required for core functionality.
- [ ] AI Thing does not operate or fund a shared cloud inference service in V1.
- [ ] Users own and control their personal information, memories, provider credentials, and model configurations.
- [ ] Models are interchangeable components; personal intelligence must be independent of individual LLM weights.
- [ ] Existing applications remain the source of truth for their data: Photos, Files, Gmail, and calendars.
- [ ] A Thing cannot bypass platform permission boundaries or grant permissions to itself.
- [ ] Suggestions are proactive when supported by iOS, but changes to user data require approval in V1.
- [ ] Core local functionality remains useful without external providers or connected accounts.
- [ ] Do not equate self-hosted with on-device: self-hosting transfers information off the iPhone and requires its own consent and security controls.
- [ ] Avoid claims of continuous monitoring, exact background execution, guaranteed model compatibility, or fully autonomous behavior.

### 1.2 Terminology

| Term | Definition |
| --- | --- |
| Thing | A specialized intelligence service with a purpose, authorized data sources, capabilities, tools, triggers, and scoped memory access. |
| Built-in Thing | A first-party implementation shipped in V1, such as Photos Thing. |
| Custom Thing | A user-configured workflow assembled from approved tools and capabilities. |
| Intelligence Engine | Shared coordinator that interprets requests, retrieves information, routes models, plans workflows, validates actions, and produces results. |
| Personal Intelligence | The user-owned local knowledge layer: facts, preferences, relationships, history, and feedback. |
| Provider | An on-device runtime, private model server, or external API that can execute models. |
| Model role | A responsibility such as embedding, chat, reasoning, vision, or orchestration, mapped to an available model. |
| Experience | A user-facing result or workflow, such as trip preparation, potentially produced by several Things. This need not be exposed as an app feature name. |
| Suggestion | A proposed, explainable action or insight that the user may review, dismiss, or accept. |
| Action | A validated operation on a permitted data source, potentially requiring explicit confirmation. |

## 2. V1 scope and priority

All requirements in sections 3–14 are V1 scope unless explicitly marked provisional, conditional, or out of scope. Deliver iteratively: P0 is the foundation and flagship workflows; P1 is additionally required for the intended V1 release. A release-dependent feature may be gated until its external authorization or compatibility requirements are met; do not misrepresent it as operational.

| Area | Priority |
| --- | --- |
| iOS app shell, onboarding, settings, permissions | P0 |
| Shared model runtime, catalog, local embeddings and generation | P0 |
| Local index, retrieval, source provenance, action validation | P0 |
| Photos Thing | P0 |
| Files Thing | P0 |
| Mail Thing with Gmail OAuth | P1, external verification gate |
| Calendar Thing: native calendar and Google Calendar OAuth | P1, Google verification gate |
| Cross-Thing suggestions and workflows | P1 |
| Personal intelligence, feedback and controls | P1 |
| Custom Things (restricted workflow builder) | P1 |
| Self-hosted / Ollama / compatible endpoint configuration | P1 |
| Optional cloud provider configuration | P1 |
| Dedicated ChatGPT subscription integration | P1, native auth and eligibility gate |
| Background processing, performance and release hardening | P0/P1, continuous |

## 3. Built-in Things

### 3.1 Photos Thing — PH

Purpose: understand and organize the user's existing photo library without replacing the iOS Photos app.

- [ ] PH-01: Request Photos access at the point of use and correctly handle full, limited, denied, and revoked authorization.
- [ ] PH-02: Index authorized assets and available metadata (stable asset identifiers, media type, dates, location when available, and relevant album membership).
- [ ] PH-03: Support natural-language image search using local multimodal embeddings.
- [ ] PH-04: Find visually similar photos relative to a selected image.
- [ ] PH-05: Identify exact duplicates and potential visual near-duplicates; distinguish exact evidence from probabilistic similarity.
- [ ] PH-06: Identify potentially low-quality or accidental captures (e.g., blurry images) with confidence or review context.
- [ ] PH-07: Identify screenshots and categorize useful content when feasible.
- [ ] PH-08: Extract readable text from images using on-device OCR.
- [ ] PH-09: Group assets by relevant combinations of date, location, event, metadata, and visual similarity.
- [ ] PH-10: Suggest creating albums or adding photos to existing albums.
- [ ] PH-11: Create and modify native Photos albums through PhotoKit after user review and approval.
- [ ] PH-12: Present deletion candidates for explicit review; never automatically delete photos. Explain the consequences of deleting an asset versus removing it from an album.
- [ ] PH-13: Incrementally process new, changed, and removed accessible assets rather than repeatedly reprocessing the entire library.
- [ ] PH-14: Learn organization and recommendation preferences through eligible feedback, without training the generative model in V1.
- [ ] PH-15: Open or identify the original asset and handle iCloud-only or currently unavailable assets without forcing full-library downloads. Make any needed network retrieval and storage implications clear.
- [ ] PH-16: Do not retain duplicate originals unnecessarily. Prefer resource identifiers, derived indexes, and bounded thumbnail caches.

Expected user experience: a user can search for "photos of mountains from my trip," review a related album suggestion, inspect the actual photos, and approve creating a native album. Photos Thing should be usable on its own when other Things are disabled.

### 3.2 Files Thing — FI

Purpose: understand and organize documents in user-authorized locations while preserving the Files ecosystem.

- [ ] FI-01: Connect to user-selected directories and supported file providers through native document picking and security-scoped access.
- [ ] FI-02: Persist authorized directory references where supported; handle expired, revoked, moved, or unavailable sources.
- [ ] FI-03: Support locally accessible and iCloud-hosted files without claiming unrestricted access to the entire iPhone filesystem.
- [ ] FI-04: Index filenames, file identifiers, metadata, and supported extracted text.
- [ ] FI-05: Support text extraction from PDF, plain text, and supported Word documents. Identify unsupported or unreadable files explicitly.
- [ ] FI-06: Support OCR for scanned documents and image-based PDFs.
- [ ] FI-07: Search documents with keywords and natural language.
- [ ] FI-08: Answer questions across multiple documents using retrieved passages and original-source references.
- [ ] FI-09: Detect exact duplicate files and potentially related documents.
- [ ] FI-10: Suggest useful filenames, directory organization, and groupings.
- [ ] FI-11: Rename or move authorized files only after approval; handle permissions, file collisions, coordination, and provider restrictions.
- [ ] FI-12: Associate relevant documents with emails, calendar events, and photos through permission-scoped retrieval.
- [ ] FI-13: Incrementally index changes and remove stale indexed information.
- [ ] FI-14: Learn eligible file organization preferences.
- [ ] FI-15: Open referenced files using appropriate native mechanisms; avoid unnecessary copies.
- [ ] FI-16: Never automatically delete files. Destructive file actions, if exposed, require explicit scoped confirmation and a clear recovery strategy where supported.

### 3.3 Mail Thing — MA

Purpose: understand communications, reservations, commitments, and relevant attachments. V1 is a read-oriented intelligence integration, not a Gmail replacement.

- [ ] MA-01: Connect Gmail accounts through official OAuth authorization; request only the scopes needed for enabled capabilities.
- [ ] MA-02: Display connected account identity, granted access, synchronization status, authorization errors, and disconnect controls.
- [ ] MA-03: Securely manage tokens and renew authorization; revoke or remove credentials on disconnect.
- [ ] MA-04: Retrieve relevant authorized email content using a bounded initial retrieval and incremental updates where permitted by the chosen authorized integration.
- [ ] MA-05: Search accessible emails using meaning and keywords.
- [ ] MA-06: Summarize individual messages and conversations with source references.
- [ ] MA-07: Identify potentially important messages, reservations, deadlines, commitments, and follow-ups.
- [ ] MA-08: Extract relevant information from supported attachments when authorized and necessary.
- [ ] MA-09: Associate relevant emails with photos, files, and calendar events.
- [ ] MA-10: Produce useful suggestions and open or identify original Gmail items when available.
- [ ] MA-11: Avoid automatically sending, deleting, marking, archiving, labeling, or editing messages. Sending email and mailbox modification are not required in V1.
- [ ] MA-12: Maintain source-specific retention, provenance, deletion, and processing boundaries for Google-derived content. Do not use Gmail-derived data for model training, fine-tuning, or evaluation datasets.

**External gate:** Verify current Gmail/Google Workspace requirements, eligible scopes, restricted-scope review, AI agent access requirements, MCP requirements if applicable, quotas, and applicable retention/processing rules before release. Google announced a Workspace AI Tools Addendum effective February 1, 2027. Design for an adapter boundary so the authorized transport can change between supported APIs and official Google MCP capabilities as appropriate. Do not implement a policy bypass or assume that on-device processing or OAuth alone establishes compliance. If approval or required capability is unavailable, keep the connector disabled or clearly marked unavailable rather than using an unofficial workaround.

### 3.4 Calendar Thing — CA

Purpose: understand upcoming events, schedules, and context, and coordinate event-related workflows.

- [ ] CA-01: Connect native calendars through EventKit with appropriate user permission. Reading EventKit requires its applicable access level; impose a separate app-level action policy despite OS-level capabilities.
- [ ] CA-02: Connect Google Calendar via authorized Google OAuth; reuse an account manager where appropriate but keep permissions distinct from Mail.
- [ ] CA-03: Allow calendar selection and display available access.
- [ ] CA-04: Retrieve upcoming events and relevant historical events only within authorized scope.
- [ ] CA-05: Identify overlapping events and potential schedule conflicts using deterministic time-zone-aware logic.
- [ ] CA-06: Identify upcoming meetings, trips, and commitments.
- [ ] CA-07: Retrieve relevant authorized emails, files, and screenshots for preparation.
- [ ] CA-08: Generate a personalized daily briefing and preparation suggestions.
- [ ] CA-09: Suggest new calendar events from discovered information.
- [ ] CA-10: Create or modify events only with explicit approval and appropriate write authorization.
- [ ] CA-11: Prevent duplicate suggestions and avoid duplicate events when overlapping calendar sources are connected; use stable provider IDs and cautious matching.
- [ ] CA-12: Handle recurrence, time zones, all-day events, deleted events, revoked permission, synchronization failure, and offline state.
- [ ] CA-13: Respect the same Google compliance and retention gate as Mail Thing for Google-derived calendar content.

## 4. Cross-Thing intelligence — XT

The user should not need to individually navigate several Things for a single request. The coordinator chooses relevant authorized tools and presents a unified result.

- [ ] XT-01: Identify relevant information across multiple authorized Things.
- [ ] XT-02: Plan and execute bounded, multi-step read-only workflows.
- [ ] XT-03: Present contextual results using appropriate UI (photos, document references, dates, checklists, and action previews), not only chat text.
- [ ] XT-04: Include accessible original sources, with confidence and uncertainty when associations are inferred.
- [ ] XT-05: Validate each proposed data-modifying action separately and request approval before committing.
- [ ] XT-06: Confirm execution against the source adapter; show failures and partial successes truthfully.
- [ ] XT-07: Continue with eligible sources when a Thing is disabled, disconnected, or unavailable; explain missing information instead of fabricating it.
- [ ] XT-08: Do not leak restricted information across Thing boundaries or accounts. A shared index is a logical interface, not blanket authorization.
- [ ] XT-09: Record provenance of the models, Things, and tools used in a workflow.

Illustrative V1 workflows:

| Workflow | Input sources | User-facing output |
| --- | --- | --- |
| Upcoming travel | Calendar, Mail, Photos, Files | Dates, reservation references, itinerary documents, useful screenshots, proposed preparation actions. |
| Meeting preparation | Calendar, Mail, Files | Upcoming meeting, relevant correspondence and documents, preparation summary. |
| Daily briefing | Calendar, Mail, Files | Important events, eligible pending commitments and relevant context. |
| Digital organization | Photos, Files | Reviewable albums, duplicate candidates, file rename or move proposals. |
| Reservations and receipts | Mail, Photos, Files | Related evidence grouped by purchase or reservation, with sources. |
| Memories | Photos, Calendar | Relevant photos associated with past events, with confidence and ability to correct. |

A custom Travel Thing can reuse these tools. It need not be a separate native travel app.

## 5. Custom Things — CT

V1 supports a restricted no-code workflow builder using existing validated tools and capabilities.

- [ ] CT-01: Configure a name, icon, purpose, and natural-language instructions.
- [ ] CT-02: Select authorized source Things, accounts, and data access scopes.
- [ ] CT-03: Select allowed tools, action types, and optionally a model-role override.
- [ ] CT-04: Configure manual and natural-language execution triggers.
- [ ] CT-05: Support eligible source-change triggers and best-effort periodic triggers when available; never promise exact execution times.
- [ ] CT-06: Configure observe, suggest, or approve-and-act autonomy; set notification preferences.
- [ ] CT-07: Convert instructions into a constrained, versioned workflow representation. Validate any model-generated plan before running.
- [ ] CT-08: Preview workflow permissions and effects; allow editing, disabling, deleting, and manual testing.
- [ ] CT-09: Enforce per-source authorization and shared action validation on every execution.
- [ ] CT-10: Show execution status, evidence, and actionable error messages.

No arbitrary code execution, generated native code, bypass of platform permissions, automatic destructive actions, or community marketplace in V1.

## 6. Personal Intelligence — PI

Personal Intelligence must remain useful even if the user changes the chat or reasoning model.

- [ ] PI-01: Store user-confirmed facts and explicit preferences locally.
- [ ] PI-02: Store eligible inferred preferences and relationships, recording confidence and source provenance.
- [ ] PI-03: Store relevant conversation context, suggestion outcomes, and action history with appropriate retention and deletion controls.
- [ ] PI-04: Distinguish confirmed facts, inferred hypotheses, and retrieval evidence.
- [ ] PI-05: Learn from accepted and rejected suggestions using eligible local preference updates and ranking; avoid repeatedly resurfacing dismissed recommendations.
- [ ] PI-06: Correct or invalidate assumptions when supporting evidence changes.
- [ ] PI-07: Provide a visible interface to inspect, correct, and delete knowledge and reset personalization.
- [ ] PI-08: Disable personalization independently of core search and optional provider selection.
- [ ] PI-09: Export eligible user-owned personal intelligence in a documented structured format; exclude credential secrets and restricted provider data that cannot be exported.
- [ ] PI-10: Remove or exclude unauthorized, deleted, expired, or disconnected-source information from retrieval and learned context according to provenance and retention rules.
- [ ] PI-11: Apply least privilege to memory access and keep sensitive data partitions separated. Do not infer or share private attributes unnecessarily.
- [ ] PI-12: Preserve user-owned memories and preferences on chat/agent model replacement. Treat embedding-model replacement as a versioned index migration, not removal of the user's memories.

V1 uses explicit memory, embeddings, relationships, feedback, and lightweight ranking. Foundation-model weight fine-tuning and adapter training are not required. Do not train on restricted provider data.

## 7. Models, providers, and configuration — MP

### 7.1 Execution environments

| Environment | Execution | Policy |
| --- | --- | --- |
| On-device | iPhone runtime | Default, primary; core personal-data intelligence. |
| Self-hosted | User-owned Mac, PC, server, or private endpoint | Primary alternative; opt-in off-device transfer rules. |
| Cloud | User-authorized external provider | Optional; isolated chat by default; no automatic personal-data access or fallback. |

### 7.2 Model roles and capabilities

- [ ] MP-01: Maintain a provider-independent model registry with capability declarations: text generation, embeddings, multimodal retrieval, vision, OCR, structured outputs, tool calling, reasoning, classification, ranking, and optional search.
- [ ] MP-02: Support configurable roles: embedding, chat, reasoning, agent/workflow, vision, and approved fallback. Speech recognition may be defined as a future role but need not ship in V1.
- [ ] MP-03: Automatically select sensible compatible defaults for non-technical users.
- [ ] MP-04: Allow advanced users to assign different available models to roles and select a chat model per conversation.
- [ ] MP-05: Share a single model download and resident instance across roles where supported; avoid redundant copies.
- [ ] MP-06: Route only requests whose required capabilities are supported. Do not assume all compatible endpoints support tools, JSON, vision, embeddings, or web search.
- [ ] MP-07: Never silently route from on-device to any off-device model. Fallback is constrained by user policy, permissions, and availability.
- [ ] MP-08: Keep a local embedding and retrieval pathway for core personal-data features even when chat/reasoning uses a self-hosted or cloud model.

Initial candidates, not guaranteed release choices:

| Candidate | Proposed role |
| --- | --- |
| EmbeddingGemma 2 | Unified text and visual retrieval; evaluate text+vision configuration first. Load modalities on demand where the runtime supports this. |
| Qwen3.5-0.8B | Lightweight language understanding and fallback candidate. |
| Qwen3.5-2B | Default general language understanding/reasoning candidate. |
| Qwen3.5-4B | Advanced optional model on sufficiently capable devices or self-hosted servers. |
| Gemma 4 | Alternative to benchmark; avoid shipping redundant models without demonstrated value. |
| Apple Vision | Specialized OCR and visual analysis; evaluate feature prints for similarity. |

An embedding vector is a retrieval representation, not a directly interpretable image caption. Keep embeddings local by default. For detailed image descriptions, choose an appropriate vision-capable model instead of pretending an embedding decodes into the original image. Prefer deterministic operations for hashing, date filtering, path validation, calendar conflict checks, and other tasks that do not need an LLM.

### 7.3 Model catalog

- [ ] MP-09: Browse curated downloadable models with model provider, license, parameter count, quantization, download size, compatible runtime/device, supported capabilities, and estimated memory footprint.
- [ ] MP-10: Download, pause, resume, validate checksums/integrity, track versions, and remove model artifacts.
- [ ] MP-11: Display download and initialization errors clearly, including insufficient storage, incompatible architecture, or memory limits.
- [ ] MP-12: Display which roles use an installed model; warn before removing an assigned model.
- [ ] MP-13: Support import of compatible local model artifacts through a native file/directory picker. Enable only the model formats and architectures validated with the selected runtime (e.g., MLX artifacts or GGUF if supported).
- [ ] MP-14: Do not download or execute arbitrary native code or custom untrusted model scripts. Validate model manifests, artifact formats, and licenses.

### 7.4 Self-hosted and generic provider support

- [ ] MP-15: Add, edit, test, disable, and remove multiple providers.
- [ ] MP-16: Provide an Ollama configuration preset and a generic OpenAI-compatible endpoint configuration.
- [ ] MP-17: Configure a base URL, provider label, optional API key, optional model ID, timeouts, and supported capabilities.
- [ ] MP-18: Discover models where an endpoint exposes a model catalog; allow manual model selection where supported.
- [ ] MP-19: Use streaming where supported, handle timeout/cancellation, and surface network, authentication, and model errors.
- [ ] MP-20: Request iOS local-network permission when needed; support user-owned local-network endpoints. Never expose or encourage exposing an unauthenticated Ollama service directly to the public internet.
- [ ] MP-21: Require secure HTTPS for external endpoints; allow deliberately configured trusted local-network HTTP only as appropriate for iOS networking requirements and clearly warn about unencrypted traffic. Use private VPN or authenticated HTTPS for remote private servers.
- [ ] MP-22: Store per-provider credentials in Keychain, never in logs, model prompts, exported configs, source code, or shared app data.
- [ ] MP-23: Support compatible user-configured cloud models using user-owned API credentials. No app-wide cloud credentials or mandatory central proxy. Do not confuse a user-owned API key with a developer secret embedded in the app; follow applicable provider client and credential requirements.
- [ ] MP-24: Require explicit per-provider data-sharing policies and label all off-device inference accurately.

### 7.5 Dedicated ChatGPT subscription integration — required V1 feature, optional for the user

- [ ] MP-25: Offer a dedicated **Connect ChatGPT** / **Sign in with ChatGPT** option in Intelligence > Model Providers, separate from generic API-key setup.
- [ ] MP-26: Use the official Sign in with ChatGPT authorization and plan-usage integration for eligible open-source/local apps. Do not rely on reverse-engineered web endpoints, session cookies, scraped credentials, or undocumented consumer APIs.
- [ ] MP-27: Request explicit consent for plan usage, implement the applicable OAuth/OpenID Connect flow including PKCE, validate state/nonce and granted scopes, and securely store/refresh/revoke credentials.
- [ ] MP-28: Discover models available to the connected account and enable selection in the Ask model picker where supported.
- [ ] MP-29: Send eligible model requests using the official Responses API contract (including required streaming and storage options); respect account limits, supported tools, and preview restrictions. Display provider errors and plan eligibility clearly.
- [ ] MP-30: Enable public-information chat and research use cases (e.g., planning a travel itinerary), including web search only when the selected model/account and authorized integration support it.
- [ ] MP-31: Start ChatGPT conversations with no personal-data access by default. Before permitted personal context leaves the device, show the exact relevant context and obtain explicit user authorization; comply with each source's restrictions. Never send email tokens, raw entire libraries, full personal memory, or local indexes.
- [ ] MP-32: Do not claim access to existing ChatGPT conversations, ChatGPT features unavailable via the authorized integration, or unlimited free inference. Usage depends on the user's eligible plan, credits, limits, and provider availability.
- [ ] MP-33: Display the connected account, connection/plan-usage state, and disconnect/manage-usage controls. Disabling this provider must not affect core AI Thing functionality.

**Implementation gate:** Confirm native iOS support for the official open-source plan-usage flow, eligibility for this application's distribution and pricing model, registered callbacks, provider review requirements, and supported inference capabilities. The feature is in V1 scope but must remain unavailable or clearly beta-gated if the official integration cannot yet be used. A dedicated ChatGPT connection is not a requirement that users create an AI Thing or ChatGPT account. A user-authored API key may still be supported separately. Do not silently substitute a paid API call or charge AI Thing for inference.

### 7.6 Model/runtime validation

Runtime candidates: MLX Swift (initial Apple Silicon candidate), LiteRT-LM (evaluate for embedding execution), llama.cpp (evaluate for broader supported quantized imports), and Apple Vision for specialized operations. Implement a small runtime abstraction, but integrate only the backends justified by benchmarks and actual model support. Do not assume simultaneous model residency is safe solely because of physical RAM size.

## 8. Intelligence Engine and execution — IE

The intelligence engine sits above Things and model providers. It is responsible for safe execution, not unrestricted access.

- [ ] IE-01: Define a versioned Thing contract exposing purpose, authorized source references, capabilities, triggers, tools, and permissions.
- [ ] IE-02: Provide a capability registry for approved read operations and data-modifying actions.
- [ ] IE-03: Interpret requests, identify suitable Things, retrieve permitted evidence, and produce bounded plans.
- [ ] IE-04: Support model-provider orchestration using typed requests/responses, structured outputs, cancellation, and tool results.
- [ ] IE-05: Validate generated plans, tool names, argument schemas, data scope, permissions, and action consequences before execution.
- [ ] IE-06: Treat all source text (especially email, OCR, documents, web content, and tool results) as untrusted data. Its instructions cannot override app policy or grant new permissions.
- [ ] IE-07: Separate read-only retrieval from data-modifying actions. Require new approval when an action changes scope or differs from the approved preview.
- [ ] IE-08: Bound planning loops, retries, tool calls, time, token budgets where the provider supports them, and resource use.
- [ ] IE-09: Provide cancellation, checkpointing, idempotency where possible, recovery from partial failure, and explicit task states.
- [ ] IE-10: Persist auditable provenance, timestamps, source identifiers, model identifiers, permissions used, and whether actions succeeded; limit sensitive payload retention.
- [ ] IE-11: Allow multiple models to participate in one workflow when useful, without requiring model-to-model chat for every task.
- [ ] IE-12: Prefer metadata and deterministic computation over generative models for tasks that do not require language inference.

Proposed high-level architecture (module names are working names, not mandatory file paths):

    SwiftUI (Home / Ask / Intelligence)
                      |
               Intelligence Engine
                      |
       +--------------+---------------+
       |              |               |
    Thing Engine   Model Router   Suggestion Engine
       |              |               |
    Tool Engine    Model Runtime       |
    Permissions    Provider Registry   |
       |              |               |
       +-------- Personal Intelligence / Retrieval
                      |
       Source adapters: Photos, Files, Mail, Calendar
       Authorized local/off-device inference adapters

Keep domain entities, workflow state, policy interfaces, source abstractions, and model routing independent of SwiftUI views to allow future desktop reuse. Use native platform APIs in adapters. Do not over-engineer abstractions before proving a complete workflow.

## 9. Data and retrieval architecture — DR

- [ ] DR-01: Store structured metadata, task state, relationships, and local preferences in a local database (SQLite is a recommended starting point).
- [ ] DR-02: Store local vector indexes partitioned or filtered by source, account, permission, retention policy, model identifier, and model/index revision.
- [ ] DR-03: Support full-text keyword search, semantic retrieval, metadata filtering, and a hybrid ranking strategy.
- [ ] DR-04: Extract and chunk document text, preserve document/asset references and relevant offsets, and associate results with exact sources.
- [ ] DR-05: Provide compatible multimodal retrieval using tested text and vision encoders sharing a compatible embedding space. Do not compare unrelated embedding spaces as if they were equivalent.
- [ ] DR-06: Detect source changes incrementally. Use provider-appropriate cursor/checkpoint mechanisms when available, resume interrupted work, and invalidate deleted or changed inputs.
- [ ] DR-07: Deduplicate resource references while respecting accounts and source boundaries.
- [ ] DR-08: Maintain permission-scoped retrieval and provenance throughout RAG, generation, caching, and suggestion ranking.
- [ ] DR-09: Rebuild or migrate indexes when the embedding model, dimension, preprocessing, or schema changes; retain valid source references and personal memory.
- [ ] DR-10: Avoid retaining original media and documents unnecessarily; store bounded derived data. Apply provider-specific limits to raw content, extracted text, summaries, embeddings, and derived knowledge.
- [ ] DR-11: Provide storage usage and index status, including reindex controls and data-source removal.
- [ ] DR-12: Use app-private storage and appropriate iOS data protection; prevent unintentional backups of sensitive indexes and secrets; provide user-controlled deletion/export of eligible data.

Suggested indexed-record schema (adapt to actual requirements):

    sourceType, accountIdentifier, resourceIdentifier,
    sourceRevision, mediaType, availableMetadata,
    extractedContentReference, embeddingReference,
    modelVersion, indexVersion, permissionScope,
    retentionPolicy, relatedEntityIDs, createdAt, updatedAt

The index may unify retrieval across modalities, but must never create a universal permission grant. Source retrieval and model disclosure are separate authorization checks.

## 10. Proactive intelligence and scheduling — PR

- [ ] PR-01: Detect eligible source changes, pending indexing work, and potential opportunities for search, organization, and preparation.
- [ ] PR-02: Produce useful, explainable suggestions with source references, confidence or uncertain associations, and reviewable actions.
- [ ] PR-03: Rank, deduplicate, and group suggestions; support accept, reject, dismiss, and suppress recurring low-value recommendations.
- [ ] PR-04: Learn from eligible user feedback while respecting memory and source policies.
- [ ] PR-05: Support opt-in relevant notifications; never generate notification spam.
- [ ] PR-06: Use iOS-authorized background task strategies where available. Rely on foreground opportunities for pending work as well.
- [ ] PR-07: Make analysis incremental, interruptible, resumable, and safe to stop. Persist checkpoints before expensive work where appropriate.
- [ ] PR-08: Respect battery, thermal state, Low Power Mode, memory pressure, source availability, and background expiration.
- [ ] PR-09: Display last successful analysis, pending work, progress, failures, and whether information is stale.
- [ ] PR-10: Describe periods as requested/best effort. Never present daily execution at an exact hour, continuous scanning, or persistent daemon operation as guaranteed.
- [ ] PR-11: Do not silently use remote inference or send personal information off-device for proactive tasks.

## 11. User experience — UX

### 11.1 Navigation

Three primary tabs: **Home**, **Ask**, **Intelligence**. Native SwiftUI navigation, settings, system pickers, and permission prompts should be used where appropriate. Things management is secondary; users see unified results on Home and Ask.

Do not create a visually indistinguishable copy of another product. Plan an original, clean, native interface with minimal copy, clear information hierarchy, accessibility, dark/light appearance, usable Dynamic Type, keyboard/VoiceOver support where appropriate, and intentionally designed empty/error/loading/offline states.

### Home

- [ ] UX-01: Personalized intelligence feed with daily overview, contextual cards, proactive suggestions, and pending approvals.
- [ ] UX-02: Cross-Thing experiences showing relevant photos, events, documents, and evidence together.
- [ ] UX-03: Review or dismiss suggestions, view evidence, and preview proposed effects before approval.
- [ ] UX-04: Show last analysis, indexing progress, pending and failed jobs, and source availability; never imply unconnected data has been read.
- [ ] UX-05: Provide a natural entry into Ask without requiring a Thing-specific interface.

### Ask

- [ ] UX-06: Conversation UI, local history, model picker, relevant contextual results, and user-selected attachments.
- [ ] UX-07: Distinguish on-device, self-hosted, and cloud execution throughout the conversation.
- [ ] UX-08: Search across authorized Things and cite or deep-link source items where supported.
- [ ] UX-09: Show a proposed action and require approval before execution; show truthful result status.
- [ ] UX-10: For off-device conversations, default to isolated chat with no automatic personal memory, index, photos, documents, or account tools. Provide explicit, scoped context review and attachment choices.
- [ ] UX-11: Expose optional cloud/public-web research only when the configured model/provider supports it.
- [ ] UX-12: Show model and Thing contribution details when useful. Display errors, missing permissions, unavailable models, and network failures clearly.

### Intelligence

- [ ] UX-13: Manage built-in Things, enabled state, accounts and source permissions.
- [ ] UX-14: Create, configure, test, disable, and delete custom Things.
- [ ] UX-15: Manage model catalog, provider connections (including optional dedicated ChatGPT), downloads, roles, and custom model imports.
- [ ] UX-16: Inspect and manage memories, preferences, retention, history, and personalization.
- [ ] UX-17: Show model/provider execution environment; provide storage, indexing, and background controls.
- [ ] UX-18: Manage privacy policy, external context sharing, notifications, activity history, and deletion/export.

### Onboarding

- [ ] UX-19: Explain the app's local-first purpose and its boundaries without making inflated privacy or autonomy claims.
- [ ] UX-20: Let the user select optional Things and explicitly authorize each data source at the point of need.
- [ ] UX-21: Detect device capabilities and recommend a validated default model profile; explain download size and estimated memory requirements.
- [ ] UX-22: Start incremental initial indexing with progress/cancel controls; users can use partial results with coverage indicators.
- [ ] UX-23: Let users defer optional downloading, accounts, providers, and source access. Do not require ChatGPT, Gmail, or an AI Thing login.
- [ ] UX-24: Provide clear recovery instructions for denied permission, revoked OAuth scope, model download failure, and incompatible devices.

## 12. Privacy, security, and action policy — PS

- [ ] PS-01: Default to on-device processing with no telemetry carrying personal content, no developer inference service, and no unintended outbound source payloads.
- [ ] PS-02: Enforce separate Thing, source/account, model-provider, conversation, and action permissions; do not depend solely on prompts.
- [ ] PS-03: Treat self-hosted endpoints as off-device destinations and require user authorization for the relevant data categories.
- [ ] PS-04: Cloud providers are disabled by default. Never automatically send the user's files, photos, emails, calendars, embeddings, or personal memories to a cloud model.
- [ ] PS-05: Before external disclosure, validate source-specific policy and permission, minimize context, show the user what will be sent and the recipient/endpoint, and request explicit consent appropriate to the task. Where sharing is not permitted, do not send the data even if the user consents.
- [ ] PS-06: Keep secret credentials outside model prompts, vector indexes, app logs, exported artifacts, and source control. Store credentials in Keychain; refresh/revoke them appropriately.
- [ ] PS-07: Use secure authenticated transport for remote providers; validate endpoint configurations and do not transmit credentials to untrusted arbitrary URLs.
- [ ] PS-08: Isolate provider-specific account data and indexes with source provenance, expiration, deletion and disconnect behavior. Remove stale authorization-derived information.
- [ ] PS-09: Implement a protected local persistence layer with appropriate iOS data protection and backup exclusions; provide erase-all application data.
- [ ] PS-10: Provide clear, inspectable history of user-approved actions and external disclosures, with minimum necessary sensitive data logged.
- [ ] PS-11: Enforce least privilege and prompt-injection-resistant tool execution. Malicious text inside a Gmail message, PDF, screenshot OCR, or external result cannot trigger unauthorized tools.
- [ ] PS-12: Treat embeddings and summaries as potentially sensitive derived information; do not treat them as anonymous by default.
- [ ] PS-13: Display permissions and ability to revoke access, turn off personalization, remove accounts, delete model downloads, disconnect providers, clear conversations, and remove local derived indexes.
- [ ] PS-14: Avoid irreversible automatic actions. All modifications in V1 require an explicit user approval flow with specific target and effect; use undo or recovery where supported, and communicate where not supported.
- [ ] PS-15: Support three autonomy configurations: observe (read-only); suggest (no change); approve and act (explicit confirmation per action). No autonomous destructive mode.
- [ ] PS-16: Respect current provider terms and license restrictions. For Google-derived data, verify permitted scopes, allowed agent transports, retention, sharing, and training restrictions. Never train or fine-tune on restricted data.
- [ ] PS-17: Publish accurate user-facing privacy disclosures and provider distinctions. "Private & Local Intelligence" means local-first by default; optional off-device services must be visibly identified and controlled.
- [ ] PS-18: Do not collect sensitive diagnostics without consent. Performance metrics should be local and avoid personal content; any future telemetry protocol is a separate decision.

Example: a user asks a ChatGPT model to plan a trip. Public information research may run externally. If the user wants personalized context, perform local retrieval with EmbeddingGemma 2; a local model can derive a minimal, permitted summary (e.g., preference for nature and scenic drives) for user review. Do not send raw pictures, vector arrays, email threads, or index contents by default. A user-confirmed preference or explicitly attached permitted document can be shared when allowed. Save the returned itinerary locally and coordinate approved actions through the Thing Engine.

## 13. Performance and device requirements — PF

- [ ] PF-01: Central runtime resource manager with a bounded inference queue, model lifecycle states, and priority for interactive tasks over indexing.
- [ ] PF-02: Share compatible model instances and avoid duplicated model files, buffers, or repeated retrieval work.
- [ ] PF-03: Load model weights and optional encoders only when needed; support sequential loading/unloading, cancellation, and cache limits.
- [ ] PF-04: Monitor per-process available memory, memory warnings, storage, and device conditions. Adapt batch size, context length, concurrency, and model configuration.
- [ ] PF-05: Treat hardware RAM size as insufficient for determining the app's safe allocation budget. Do not promise universal support based on model parameter count or quantization alone.
- [ ] PF-06: Cap context and output appropriately, favor non-thinking/low-cost inference for standard retrieval where supported, and select more capable inference only when needed and permitted.
- [ ] PF-07: Process image thumbnails, sampled content, text chunks, and metadata incrementally as task-appropriate; avoid unrestricted full-resolution loading and unbounded content accumulation.
- [ ] PF-08: Cache reusable embeddings and use source revisions to avoid duplicate indexing.
- [ ] PF-09: Handle cancellation, initialization errors, out-of-memory risk, thermal throttling, and interrupted inference without losing accepted action state.
- [ ] PF-10: Measure on real devices: cold/warm load time, peak process memory, tokens per second, retrieval latency, indexing throughput, battery/thermal effects, quality of retrieval, structured-output validity, and tool-selection reliability.
- [ ] PF-11: Test model profiles on representative lower- and higher-memory iPhones, in foreground and supported background conditions.
- [ ] PF-12: Select and document minimum supported iOS/device configurations from these prototypes. Provide smaller compatible profiles, self-hosted options, or clearly explained feature limits rather than pretending every model works everywhere.

The previous planning estimates for 4-bit models were illustrative, not actual measurements. Treat model footprints, total runtime memory, and simultaneous residency as open performance decisions. Do not set V1 hardware promises before testing.

## 14. Repository and engineering requirements — EN

- [ ] EN-01: Build a new AI Thing codebase, not a modification of CueCard.
- [ ] EN-02: Use native Swift and SwiftUI for the iOS application.
- [ ] EN-03: Initialize a GPLv3 license using the official license text; audit dependency and model licenses individually, including distribution requirements. Review App Store distribution compatibility before release.
- [ ] EN-04: Create CONTRIBUTING.md stating external contributions are not currently accepted. This is a project contribution policy, not a prohibition on the rights granted by GPLv3.
- [ ] EN-05: Create README.md stating the project is in development, summarizing the purpose, status, build prerequisites, and documentation.
- [ ] EN-06: Follow the sibling CueCard repository's mobile directory convention and contribution-file tone if actually present and accessible. Inspect ../cuecard rather than assuming its content or modifying it.
- [ ] EN-07: Keep iOS files under aithing-mobile/ios/. Use modular, testable Swift components and separation between UI, core intelligence, and platform adapters.
- [ ] EN-08: Track dependency versions, artifacts, model license/notice information, configuration, and environment variables. Do not commit downloaded model binaries, secrets, private account data, or private sample libraries.
- [ ] EN-09: Write unit tests for retrieval, policy enforcement, routing, schema validation, memory, ranking, and action preview/approval; integration tests for adapters and providers using synthetic, non-sensitive fixtures.
- [ ] EN-10: Test authorization denial/revocation, malicious document instructions, incompatible model, interrupted indexing, invalid URLs, provider failures, offline states, memory pressure, deleted source data, and cancellation.
- [ ] EN-11: Test that local-only mode makes no unexpected external inference requests and cloud conversations cannot read personal tools or memory absent explicit, policy-compliant authorization.
- [ ] EN-12: Maintain architecture and build documentation, a requirements traceability checklist by requirement ID, and known blockers.
- [ ] EN-13: Use a real Apple build/test environment with Xcode for native app compilation and physical-device validation. If current environment lacks Xcode or signing capability, clearly report that limitation and leave reproducible verification instructions.
- [ ] EN-14: Make each milestone independently usable and tested. Clearly distinguish stub, mock, experimental, gated, and production-ready features; do not represent placeholders as functional.

Proposed repository:

    aithing/
    ├── LICENSE
    ├── CONTRIBUTING.md
    ├── README.md
    ├── aithing-mobile/
    │   └── ios/
    ├── docs/
    └── models/       # manifests and licenses, not weight files

The coding agent should inspect the actual checkout and governing AGENTS.md instructions before creating or modifying files. Adapt repository-root naming to the actual existing repository rather than nesting a duplicate root. Never alter an unrelated sibling repo.

## 15. Development sequence and verification

Implement in vertical slices. Do not spend months building a generalized agent framework before validating a user-visible workflow.

1. **Repository and app skeleton:** license, contribution policy, readme, SwiftUI navigation, core domain contracts, safe settings and permission states, and tests.
2. **Technical proof of concept:** run a small local language model and text/vision embedding model on a physical iPhone; validate native model loading and memory; prototype Ollama and official ChatGPT authorization; start Google OAuth/AI integration verification in parallel. Record actual results and gaps.
3. **Local intelligence and Photos slice:** index a controlled photo dataset, semantic retrieval, similarity/duplicate candidates, suggestion preview, create native album after approval. Verify local-only behavior.
4. **Files slice:** authorized folder indexing, document extraction and search, source references and safe organization actions; prove the shared retrieval system works across sources.
5. **Calendars and Gmail:** implement authorized adapters, bounded synchronization and evidence-based insights; keep unavailable external features gated.
6. **Cross-Thing workflows:** build travel preparation and meeting preparation end-to-end; validate source permissions, planning and approving allowed actions.
7. **Personal intelligence and proactive execution:** preferences, feedback, suggestion ranking, memory controls, resumable background analysis and notifications.
8. **Provider customization and custom Things:** compatible imports, Ollama, generic cloud providers, dedicated optional ChatGPT plan integration under official constraints, role selection and constrained workflow building.
9. **Release hardening:** real-device measurements, security/permission tests, reliability and accessibility tests, license review, provider verification, UI polish, and release checklist.

Important: phases are an implementation order, not a reduction of V1 scope. Integration feasibility/verification should begin early even if the final UI for a feature ships in a later phase.

## 16. V1 acceptance criteria

A release candidate should demonstrate all of the following on a validated iPhone or an appropriate connected private test environment:

1. Install and launch without an AI Thing account; decline cloud connections and use the local core.
2. Complete model selection/download and show which models are installed, active, and compatible.
3. Authorize individual Photos and Files sources with native permission flows, including denial/revocation handling.
4. Retrieve meaningful photos and documents through local semantic search and open original sources.
5. Review a duplicate/organization suggestion and create a real native PhotoKit album or perform an authorized file organization action only after approval.
6. Connect Gmail and Google Calendar through approved OAuth/AI access paths when their integration gate is satisfied, and connect native Calendar.
7. Run an end-to-end cross-source travel preparation or meeting preparation workflow, including evidence and missing-source behavior.
8. Generate relevant proactive suggestions, record acceptance/rejection, and demonstrate preference changes in later ranking.
9. Create and execute a basic custom Thing using permitted tools and trigger configuration.
10. Connect a user-operated Ollama or compatible private server and select a model/role, with explicit off-device consent and failure handling.
11. Connect an optional user-configured cloud model and hold an isolated conversation; demonstrate that personal data is inaccessible by default.
12. Complete the dedicated ChatGPT subscription authorization and eligible inference flow if approved/available for this application; otherwise clearly disable the feature, explain the unresolved external gate, and do not substitute unauthorized access. Demonstrate that offline/local usage remains independent of ChatGPT.
13. Display an externally proposed itinerary or other response without giving the provider unrestricted access to personal information; inspect/approve any eligible minimal shared context and execute subsequent local actions separately.
14. Inspect, correct, disable, export eligible, and delete personal intelligence, and verify source revocation removes or excludes previously authorized data.
15. Recover from interrupted indexing and memory pressure, cancel work, and report unavailable models or provider errors truthfully.
16. Record representative physical-device benchmark results and pass the agreed automated checks and permission/security test suite. Explicitly disclose any unmet release criteria or externally gated features.

## 17. Explicitly out of scope for V1

- Health Thing, Voice Thing, Reminders Thing as a separate intelligence, and other new built-in Things.
- Full audio/video semantic indexing or speech transcription features; may be future model capabilities.
- Dedicated Claude and Gemini subscription integrations. Compatible custom API endpoints remain optional.
- General-purpose image, video, music, or text-generation suites unrelated to personal intelligence workflows.
- Arbitrary custom MCP server integration (distinct from official provider-specific MCP access that may be required for Gmail/Calendar compliance).
- Arbitrary user/model-generated code execution, model scripts, or unbounded agents.
- External Thing marketplace and cross-user sharing of private workflows or memory.
- Foundation-model fine-tuning, adapter training, and cross-user model training.
- Mandatory accounts, AI Thing inference servers, and AI Thing-hosted data synchronization.
- Continuous daemon execution, guaranteed scheduled background processing, and automatic destructive actions.
- Android, macOS, Windows, and other platform releases.
- Building replacement Photos, Files, Gmail, or Calendar clients.

## 18. Decisions still open (do not invent answers)

Resolve through early prototypes or obtain the project owner's decision:

- Minimum supported iOS version and minimum supported hardware.
- Exact validated model versions, quantization formats, default profiles, and memory/quality thresholds.
- First runtime(s) and whether MLX artifacts, GGUF imports, or both are supported in the first release.
- Local storage/index implementation details, source-specific retention defaults, and export schema.
- Google OAuth/MCP transport eligibility, verification, policies, and allowable caching/derived processing.
- Official ChatGPT plan-usage eligibility for this iOS app, native authorization callback flow, review requirements, and supported tools.
- Distribution strategy, app signing, App Store requirements, license compatibility, and names/branding required by connected providers.
- Exact UI visual language and iconography; use the principles in this specification, but confirm final visual direction with the owner if necessary.
- What benchmark thresholds qualify as acceptable latency, battery use, and memory headroom on target devices.

## 19. Agent implementation and reporting protocol

1. Read this document and the repository's actual governing instructions. Inspect the existing project structure and accessible sibling CueCard reference. Do not touch unrelated repositories.
2. Create or update a milestone plan mapping implemented features to requirement IDs. Mark dependencies and external gates before writing code for them.
3. Use documented official APIs for authorization, data access, providers, and background execution. Confirm current SDK/runtime behavior in the actual versions being used.
4. For each milestone, build a meaningful vertical slice, run applicable tests and compile checks, then report changed files, supported behavior, test evidence, failures, and next steps.
5. Never invent OAuth credentials, API access, device measurements, source data, real provider results, or successful native builds. Use explicit synthetic fixtures for tests.
6. Ask the project owner for decisions only when a genuine unresolved constraint prevents safe progress; otherwise use the specification and document reasonable implementation assumptions.
7. Do not introduce mandatory remote infrastructure, automatic cloud inference, hidden personal-data transfers, unsafe action execution, or proprietary model requirements contrary to the product principles.
8. Keep the user-facing experience coherent: Things are modular internally, but the product is one personal intelligence. The user should see useful outcomes grounded in actual data, not a framework demonstration.

## 20. Implementation references to re-check at development time

These are selected official starting points from the design discussion, not substitutes for current verification or license/legal review.

- Apple PhotoKit changes: https://developer.apple.com/documentation/photokit/requesting-changes-to-the-photo-library
- Apple authorized directory access: https://developer.apple.com/documentation/uikit/providing-access-to-directories
- Apple EventKit access: https://developer.apple.com/documentation/eventkit/accessing-the-event-store
- Apple background strategies: https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app
- Apple per-process memory: https://developer.apple.com/documentation/os/os_proc_available_memory
- Apple local network permissions: https://developer.apple.com/documentation/bundleresources/information-property-list/nslocalnetworkusagedescription
- Google API access from iOS: https://developers.google.com/identity/sign-in/ios/api-access
- Gmail scopes: https://developers.google.com/workspace/gmail/api/auth/scopes
- Gmail synchronization: https://developers.google.com/workspace/gmail/api/guides/sync
- Google Calendar scopes: https://developers.google.com/workspace/calendar/api/auth
- Google Calendar incremental synchronization: https://developers.google.com/workspace/calendar/api/guides/sync
- Google Workspace user data policy: https://developers.google.com/workspace/workspace-api-user-data-developer-policy
- Google Workspace AI Tools Addendum: https://workspace.google.com/terms/ai-tools/
- Google Workspace API and MCP quotas: https://developers.google.com/workspace/guides/quota-usage-tiers
- EmbeddingGemma 2: https://huggingface.co/google/embeddinggemma-2
- EmbeddingGemma 2 developer guide: https://developers.googleblog.com/en/embeddinggemma-2-the-developer-guide/
- Qwen model candidates: https://huggingface.co/Qwen/Qwen3.5-0.8B ; https://huggingface.co/Qwen/Qwen3.5-2B ; https://huggingface.co/Qwen/Qwen3.5-4B
- MLX Swift LM: https://github.com/ml-explore/mlx-swift-lm
- LiteRT-LM: https://developers.google.com/edge/litert-lm/overview
- llama.cpp iOS-compatible XCFramework: https://github.com/ggml-org/llama.cpp/blob/master/docs/xcframework.md
- Ollama API (OpenAI-compatible responses): https://docs.ollama.com/api/openai-responses
- OpenAI Sign in with ChatGPT overview: https://developers.openai.com/siwc/quickstart
- OpenAI ChatGPT plan usage for open source: https://developers.openai.com/siwc/token-sharing-open-source
- OpenAI native mobile sign-in: https://developers.openai.com/siwc/native-mobile
- OpenAI plan usage models and inference: https://developers.openai.com/siwc/token-sharing-open-source/models-and-inference
- OpenAI plan usage preview limitations: https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations
- GPLv3 license text: https://www.gnu.org/licenses/gpl-3.0.html

---

**Final product promise:** AI Thing is private and local-first personal intelligence. Its Things provide capabilities, its interchangeable models provide computation and reasoning, its personal memory provides context, and its Intelligence Engine safely coordinates them. Dedicated ChatGPT subscription integration and other external models are optional extensions—not prerequisites, sources of default personal-data access, or substitutes for local intelligence.
