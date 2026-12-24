# Plan A: QuickContext - Text Selection AI Tool

## Vision Statement
**"AI assistance at the speed of thought"**

Transform AIThing into a lightning-fast text selection tool that appears instantly when you highlight text, providing AI-powered actions in under 200ms. Like PopClip meets Google Agent - contextual, quick, and powerful.

---

## Target Users

| Segment | Use Case | Pain Point Solved |
|---------|----------|-------------------|
| **Knowledge Workers** | Quick summaries, translations, explanations | No more copy-paste to ChatGPT |
| **Google Workspace Users** | Create events, tasks, emails from selected text | Manual data entry across apps |
| **Developers** | Explain code, fix bugs, generate docs | Context switching to AI tools |
| **Writers/Researchers** | Rewrite, fact-check, cite sources | Workflow interruption |
| **Multilingual Users** | Instant translation | Tab switching for translations |

---

## Core Value Proposition

1. **Speed First**: Actions complete in <500ms for common tasks
2. **Zero Context Switching**: AI comes to you, not the other way around
3. **Google Agent Power**: Complex multi-step automations (not just chat)
4. **Privacy-First**: BYOK model, local storage, no cloud dependency

---

## Feature Breakdown

### Tier 1: Core Features (MVP)

#### 1.1 Text Selection Trigger
```
User selects text → Floating toolbar appears → User clicks action → Result appears
```

- Detect text selection globally (all apps on macOS)
- Appear within 100ms of selection
- Position intelligently (above/below selection, never off-screen)
- Dismiss on click-away or Escape

#### 1.2 Quick Actions Menu
| Action | Icon | Description | Response Time |
|--------|------|-------------|---------------|
| Summarize | 📝 | Condense selected text | <1s |
| Explain | 💡 | Explain like I'm 5 | <1s |
| Translate | 🌐 | Translate to preferred language | <500ms |
| Fix Grammar | ✏️ | Correct spelling/grammar | <500ms |
| Rewrite | 🔄 | Rewrite in different tone | <1s |
| Copy Clean | 📋 | Copy without formatting | Instant |
| Search | 🔍 | Search Google/Perplexity | Instant |

#### 1.3 Inline Response Display
- Results appear in floating panel below toolbar
- Copy result with one click
- Replace original text (where supported)
- Expand for full response

#### 1.4 Settings & Customization
- Choose default AI model (Claude, GPT, Gemini)
- Set preferred translation language
- Enable/disable specific actions
- Custom keyboard shortcut to trigger

---

### Tier 2: Google Agent Integration

#### 2.1 Smart Actions (Google Agent Powered)
| Action | What It Does | Example |
|--------|--------------|---------|
| **Create Event** | Parse text, create Google Calendar event | "Meeting with John tomorrow at 3pm" → Calendar event |
| **Add Task** | Create Google Task from text | "TODO: Review PR by Friday" → Task created |
| **Draft Email** | Open Gmail compose with drafted response | Select email text → "Reply professionally" |
| **Add to Sheet** | Append data to specified Google Sheet | Select table data → Add to expense tracker |
| **Create Doc** | Create new Google Doc with content | Select notes → "Create meeting summary doc" |

#### 2.2 Multi-Step Workflows
```
Example: "Schedule Follow-up"
1. User selects meeting notes
2. Clicks "Schedule Follow-up"
3. Google Agent:
   - Extracts action items
   - Creates tasks for each
   - Drafts follow-up email
   - Suggests calendar time for review
4. User approves all with one click
```

#### 2.3 Context-Aware Suggestions
- In Gmail: Show email-specific actions (Reply, Forward, Create Task)
- In Google Docs: Show document actions (Summarize Doc, Create Outline)
- In Calendar: Show event actions (Reschedule, Add Attendees)

---

### Tier 3: Advanced Features

#### 3.1 Custom Actions (User-Defined)
```json
{
  "name": "Tweet Thread",
  "icon": "🐦",
  "prompt": "Convert this into a Twitter thread with hooks and hashtags",
  "model": "claude-sonnet-4"
}
```

#### 3.2 Multi-Agent Support
- **Google Agent**: Workspace automation
- **Claude**: Complex reasoning, writing
- **GPT-4o**: Vision, quick responses
- **Custom MCP Agents**: GitHub, Notion, Slack, etc.

#### 3.3 Clipboard History + AI
- Track last 50 clipboard items
- Search clipboard with natural language
- "Find that code snippet about authentication"

#### 3.4 Quick Commands (No Selection Needed)
- Global hotkey (Cmd+Shift+Space) opens command palette
- Type natural language commands
- "Create a meeting with Sarah for next Tuesday"
- "What's on my calendar tomorrow?"

---

## Technical Architecture

### System Overview
```
┌─────────────────────────────────────────────────────────────┐
│                      QuickContext App                        │
├─────────────────────────────────────────────────────────────┤
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────┐  │
│  │   System    │  │   Floating  │  │    Agent Engine     │  │
│  │  Monitor    │  │     UI      │  │                     │  │
│  │             │  │             │  │  ┌───────────────┐  │  │
│  │ - Selection │  │ - Toolbar   │  │  │ Google Agent  │  │  │
│  │ - Clipboard │  │ - Results   │  │  │ (ADK)         │  │  │
│  │ - Context   │  │ - Settings  │  │  ├───────────────┤  │  │
│  │             │  │             │  │  │ Claude Agent  │  │  │
│  └──────┬──────┘  └──────┬──────┘  │  ├───────────────┤  │  │
│         │                │         │  │ OpenAI Agent  │  │  │
│         │                │         │  ├───────────────┤  │  │
│         └────────────────┴─────────│  │ MCP Agents    │  │  │
│                                    │  └───────────────┘  │  │
│                                    └─────────────────────┘  │
├─────────────────────────────────────────────────────────────┤
│                    Tauri Backend (Rust)                      │
│  - Global event hooks (Accessibility API)                    │
│  - Window management (NSPanel)                               │
│  - Secure storage (API keys)                                 │
│  - IPC bridge                                                │
└─────────────────────────────────────────────────────────────┘
```

### Tech Stack
| Component | Technology | Rationale |
|-----------|------------|-----------|
| Framework | Tauri 2 | Existing, cross-platform, small binary |
| Frontend | Vanilla JS/Preact | Fast, minimal bundle |
| Backend | Rust | Performance, system access |
| Text Detection | macOS Accessibility API | Native, reliable |
| Google Agent | ADK TypeScript | Official Google SDK |
| AI Providers | Direct API calls | BYOK, no middleware |
| Storage | Tauri plugin-store | Secure, local |

### Key Technical Challenges

#### 1. Global Text Selection Detection (macOS)
```rust
// Using Accessibility API
AXObserverCreate(pid, callback, &observer)
AXObserverAddNotification(observer, element, kAXSelectedTextChangedNotification)
```

#### 2. Fast UI Rendering
- Pre-render toolbar components
- Use CSS transforms (GPU accelerated)
- Lazy load agent responses
- Stream responses character-by-character

#### 3. Google Agent Integration
```typescript
// ADK TypeScript integration
import { Agent } from '@anthropic-ai/adk';

const googleAgent = new Agent({
  model: 'gemini-2.0-flash',
  tools: [
    googleCalendarTool,
    googleTasksTool,
    gmailTool,
    googleSheetsTool,
    googleDocsTool
  ]
});

// Execute workflow
const result = await googleAgent.run({
  input: selectedText,
  action: 'create_event'
});
```

---

## User Experience Flow

### Basic Flow: Quick Action
```
1. User highlights text in any app
2. QuickContext toolbar fades in (100ms)
3. User clicks "Summarize"
4. Loading indicator (subtle pulse)
5. Summary appears in floating panel (under 1s)
6. User clicks "Copy" or clicks away to dismiss
```

### Advanced Flow: Google Agent Action
```
1. User highlights meeting notes
2. QuickContext toolbar appears
3. User clicks "Schedule Follow-up" (Google Agent action)
4. Panel expands showing:
   - Extracted action items (3)
   - Proposed calendar event
   - Draft follow-up email
5. User clicks "Create All"
6. Success confirmation with links to created items
```

### Settings Flow
```
1. User clicks gear icon in toolbar (or uses Cmd+,)
2. Compact settings panel appears:
   - AI Provider selection
   - API key input
   - Language preferences
   - Custom actions editor
   - Google account connection
3. Changes save automatically
```

---

## Development Phases

### Phase 1: Foundation (Weeks 1-3)
- [ ] Implement global text selection detection (Accessibility API)
- [ ] Create floating toolbar UI component
- [ ] Basic actions (Copy, Search)
- [ ] Settings panel with API key storage
- [ ] Single AI provider integration (Claude)

### Phase 2: AI Actions (Weeks 4-6)
- [ ] Integrate all AI providers (Claude, GPT, Gemini)
- [ ] Implement core actions (Summarize, Explain, Translate, Fix, Rewrite)
- [ ] Streaming responses
- [ ] Response panel with copy/replace functionality
- [ ] Action loading states and error handling

### Phase 3: Google Agent (Weeks 7-10)
- [ ] Google OAuth integration
- [ ] ADK TypeScript setup
- [ ] Calendar event creation from text
- [ ] Task creation from text
- [ ] Gmail draft creation
- [ ] Google Sheets append
- [ ] Multi-step workflow engine

### Phase 4: Polish & Advanced (Weeks 11-14)
- [ ] Custom actions editor
- [ ] Clipboard history with AI search
- [ ] Command palette (no selection mode)
- [ ] MCP server support
- [ ] Performance optimization (<200ms toolbar appearance)
- [ ] App-specific context detection

### Phase 5: Launch (Weeks 15-16)
- [ ] Beta testing
- [ ] Documentation
- [ ] Website update
- [ ] Product Hunt launch
- [ ] Marketing materials

---

## Competitive Analysis

| Feature | QuickContext | PopClip | Raycast | Selectly |
|---------|--------------|---------|---------|----------|
| Text Selection Trigger | ✅ | ✅ | ❌ | ✅ |
| Multiple AI Providers | ✅ | ❌ | ✅ | ✅ |
| Google Workspace Integration | ✅ (Deep) | ❌ | ✅ (Basic) | ❌ |
| Custom Actions | ✅ | ✅ | ✅ | ✅ |
| Multi-Agent Support | ✅ | ❌ | ❌ | ❌ |
| MCP Protocol | ✅ | ❌ | ❌ | ❌ |
| Privacy-First (BYOK) | ✅ | ❌ | ❌ | ✅ |
| Cross-Platform | ✅ (Planned) | ❌ | ❌ | ✅ (Chrome) |
| Price | Free/BYOK | $29 | $12/mo | Free |

### Unique Differentiators
1. **Deep Google Agent integration** - Not just API calls, actual agentic workflows
2. **Multi-agent architecture** - Choose the right agent for each task
3. **Privacy-first** - BYOK, no data collection
4. **MCP support** - Extensible to any service

---

## Monetization Strategy

### Model: Freemium + BYOK

| Tier | Price | Features |
|------|-------|----------|
| **Free** | $0 | BYOK mode, all AI actions, basic Google integration |
| **Pro** | $8/mo | Hosted API keys, unlimited actions, priority support |
| **Team** | $15/user/mo | Shared custom actions, team templates, admin controls |

### Revenue Projections (Year 1)
- Target: 10,000 free users, 5% conversion = 500 Pro users
- Revenue: 500 × $8 × 12 = $48,000/year
- Plus Team tier: ~$20,000/year
- **Total: ~$68,000/year**

---

## Success Metrics

| Metric | Target (3 months) | Target (12 months) |
|--------|-------------------|---------------------|
| Daily Active Users | 1,000 | 10,000 |
| Actions per User/Day | 15 | 25 |
| Google Agent Actions/Day | 500 | 10,000 |
| Time to First Action | <200ms | <150ms |
| User Retention (30-day) | 40% | 60% |

---

## Risks & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|
| Accessibility API changes | Low | High | Abstract detection layer, fallback methods |
| Google API rate limits | Medium | Medium | Caching, batch operations, user quotas |
| Competition from Raycast | High | Medium | Focus on Google integration differentiator |
| User privacy concerns | Medium | High | Open source, local-first, transparent data handling |

---

## Summary

**QuickContext** transforms AIThing into a speed-focused, text-selection-triggered AI assistant that brings the power of Google Agent and multiple AI providers directly to wherever you're working. By focusing on sub-second response times and deep Google Workspace integration, it fills a gap that neither PopClip (no AI) nor Raycast (no text selection trigger, weak Google integration) addresses.

**Key Bet**: Users want AI assistance that doesn't require context switching - bring the AI to the content, not the content to the AI.

---

## Next Steps

1. Validate text selection detection on macOS (Accessibility API POC)
2. Design toolbar UI mockups
3. Set up Google ADK TypeScript project
4. Create Google OAuth flow
5. Build MVP with 3 core actions
