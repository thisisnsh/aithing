# Plan C: CursorCompanion - Context-Aware Floating AI Bubble

## Vision Statement
**"AI that follows you everywhere"**

A small, intelligent floating bubble that lives near your cursor, aware of what app you're in and what you're working on. It suggests relevant actions, provides quick AI assistance, and connects to Google Agent for deep workspace automation - all without ever leaving your current context.

---

## Core Concept

Imagine a tiny AI companion that floats near your cursor (but never in the way). It's aware of:
- What app you're using
- What you're working on
- Your Google Workspace context
- Your recent actions

It proactively offers help and instantly executes commands.

```
┌─────────────────────────────────────────────────────────────┐
│                                                              │
│    Your Document or App                                      │
│                                                              │
│    Lorem ipsum dolor sit amet, consectetur                   │
│    adipiscing elit. Sed do eiusmod tempor...                │
│                                              ┌────┐         │
│                                       cursor │ 🔮 │ ← bubble│
│                                              └────┘         │
│                                                              │
│    ...incididunt ut labore et dolore magna                  │
│    aliqua.                                                  │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

---

## Target Users

| Segment | Why It Works | Example Scenario |
|---------|--------------|------------------|
| **Multitaskers** | Context switches with them | Working in Docs → Sheets → Email, AI adapts |
| **Visual Workers** | Non-intrusive, follows gaze | Designers, writers who hate popups |
| **Google Workspace Users** | Deep integration where they work | Suggestions based on current document |
| **Keyboard-Averse** | Mouse-centric workflow | Click-to-action instead of shortcuts |

---

## The Bubble States

### State 1: Dormant
```
┌──────────────────────────────┐
│      cursor                  │
│         ↓                    │
│         ▪  ← tiny dot        │
│                              │
│  - Nearly invisible          │
│  - 8px indicator             │
│  - Pulses subtly when        │
│    suggestions available     │
└──────────────────────────────┘
```

### State 2: Aware (Hover/Proximity)
```
┌──────────────────────────────┐
│         cursor               │
│            ↓                 │
│         ┌────┐               │
│         │ 🔮 │ ← 32px bubble │
│         └────┘               │
│                              │
│  - Shows when cursor nearby  │
│  - App-specific icon         │
│  - Click to expand           │
└──────────────────────────────┘
```

### State 3: Quick Actions
```
┌──────────────────────────────────────┐
│            cursor                    │
│               ↓                      │
│         ┌────────────────────┐       │
│         │ 🔮  📝  📅  ✉️  ⚙️ │       │
│         └────────────────────┘       │
│                                      │
│  - Horizontal action strip           │
│  - Context-aware actions             │
│  - In Docs: Summarize, Rewrite       │
│  - In Calendar: New Event, Find Time │
│  - In Gmail: Reply, Summarize        │
└──────────────────────────────────────┘
```

### State 4: Expanded Interface
```
┌────────────────────────────────────────────┐
│              cursor                        │
│                 ↓                          │
│         ┌────────────────────────┐         │
│         │  🔮 CursorCompanion    │         │
│         ├────────────────────────┤         │
│         │                        │         │
│         │  Context: Google Docs  │         │
│         │  Doc: "Q4 Planning"    │         │
│         │                        │         │
│         │  Suggestions:          │         │
│         │  • Summarize document  │         │
│         │  • Create action items │         │
│         │  • Share with team     │         │
│         │                        │         │
│         │  [Ask anything...]     │         │
│         └────────────────────────┘         │
│                                            │
│  - Full interface                          │
│  - Shows current context                   │
│  - Smart suggestions                       │
│  - Free-form input                         │
└────────────────────────────────────────────┘
```

---

## Feature Breakdown

### Tier 1: Core Features (MVP)

#### 1.1 Cursor-Following Behavior
- Bubble maintains fixed offset from cursor (e.g., 60px right, 30px down)
- Smooth following with slight lag (feels natural, not jittery)
- Smart positioning: avoids screen edges, stays visible
- Respects "dead zones" (dock, menubar, other floating windows)

#### 1.2 App Context Detection
| App | Context Detected | Actions Offered |
|-----|------------------|-----------------|
| Google Docs | Document name, selected text | Summarize, Rewrite, Expand |
| Google Sheets | Sheet name, selected cells | Analyze, Formula help, Chart |
| Gmail | Email subject, sender | Reply, Summarize, Create task |
| Google Calendar | Event details | Reschedule, Add notes, Invite |
| Chrome | Page URL, selected text | Summarize page, Save to Docs |
| VS Code | File name, language | Explain code, Fix bug, Document |
| Slack | Channel, conversation | Summarize thread, Draft reply |

#### 1.3 Quick Action Strip
- Expands on hover (not click) for speed
- Shows 4-5 most relevant actions
- Actions change based on detected context
- Keyboard numbers (1-5) select actions

#### 1.4 Minimal Expanded View
- 300x200px floating panel
- Current context summary
- 3-5 suggested actions
- Single-line command input
- Streaming AI responses

---

### Tier 2: Google Agent Deep Integration

#### 2.1 Document-Aware Actions (Google Docs)
```
Context: You're editing "Project Proposal v2"

Suggestions:
┌─────────────────────────────────────────┐
│ 📄 Project Proposal v2                  │
│                                         │
│ Quick Actions:                          │
│ • "Summarize for executive review"      │
│ • "Check against project template"      │
│ • "Create tasks from action items"      │
│ • "Share draft with @marketing"         │
│                                         │
│ Last edit: 5 minutes ago                │
│ Collaborators: 3 viewing                │
└─────────────────────────────────────────┘
```

#### 2.2 Spreadsheet Intelligence (Google Sheets)
```
Context: Selected cells A1:D10 in "Budget Tracker"

Suggestions:
┌─────────────────────────────────────────┐
│ 📊 Budget Tracker - A1:D10              │
│                                         │
│ • "Create chart from selection"         │
│ • "Explain this formula"                │
│ • "Find anomalies in data"              │
│ • "Export to PDF for report"            │
│                                         │
│ AI Analysis: "Expenses up 15% vs Q3"    │
└─────────────────────────────────────────┘
```

#### 2.3 Email Intelligence (Gmail)
```
Context: Reading email from "sarah@company.com"

Suggestions:
┌─────────────────────────────────────────┐
│ ✉️ Re: Project Timeline                 │
│    From: Sarah Johnson                  │
│                                         │
│ • "Draft professional reply"            │
│ • "Create task: Review by Friday"       │
│ • "Add meeting to discuss"              │
│ • "Summarize email thread"              │
│                                         │
│ Sentiment: Urgent, needs response       │
└─────────────────────────────────────────┘
```

#### 2.4 Calendar Intelligence
```
Context: Viewing "Team Standup" event

Suggestions:
┌─────────────────────────────────────────┐
│ 📅 Team Standup (in 30 minutes)         │
│    Attendees: 5                         │
│                                         │
│ • "Prepare standup notes from tasks"    │
│ • "Suggest agenda based on week"        │
│ • "Find conflicting meetings"           │
│ • "Send reminder to attendees"          │
│                                         │
│ Prep: You have 3 incomplete tasks       │
└─────────────────────────────────────────┘
```

---

### Tier 3: Advanced Features

#### 3.1 Cross-App Workflows
```
Example: Research → Document → Email

1. In Chrome: "Save this article to research folder"
2. In Docs: "Add key points from saved research"
3. In Gmail: "Draft email with summary of findings"

Bubble maintains context across app switches.
```

#### 3.2 Learning from Behavior
- Tracks frequently used actions per app
- Promotes most-used actions to primary slots
- Learns preferred AI responses (tone, length)
- Suggests based on time of day patterns

#### 3.3 Voice Mode
- Hold bubble + speak
- Hands-free commands
- "Create event for tomorrow at 3pm"
- Visual feedback while processing

#### 3.4 Multi-Agent Routing
```
Based on task, routes to best agent:
- Google tasks → Google Agent (ADK)
- Complex reasoning → Claude
- Code assistance → GPT-4 or Claude
- Quick lookups → Gemini Flash
```

#### 3.5 Bubble Personalities
```
Choose your companion style:
- 🔮 Mystic - Elegant, minimal
- 🤖 Robot - Technical, precise
- 🦊 Fox - Friendly, helpful
- 💼 Pro - Business, efficient
```

---

## Technical Architecture

### System Overview
```
┌─────────────────────────────────────────────────────────────┐
│                    CursorCompanion App                       │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌─────────────────────────────────────────────────────┐    │
│  │              Cursor Tracking Engine                  │    │
│  │  - Mouse position polling (60 FPS)                  │    │
│  │  - Dead zone detection                               │    │
│  │  - Smart positioning algorithm                       │    │
│  │  - Screen bounds awareness                           │    │
│  └─────────────────────────────────────────────────────┘    │
│                           │                                  │
│  ┌─────────────────────────────────────────────────────┐    │
│  │              Context Detection Engine                │    │
│  │  ┌───────────────┐  ┌───────────────────────────┐   │    │
│  │  │  App Detector │  │  Content Analyzer         │   │    │
│  │  │               │  │                           │   │    │
│  │  │ - Bundle ID   │  │ - Window title parsing    │   │    │
│  │  │ - Window info │  │ - URL extraction          │   │    │
│  │  │ - Active app  │  │ - Selection detection     │   │    │
│  │  └───────────────┘  └───────────────────────────┘   │    │
│  └─────────────────────────────────────────────────────┘    │
│                           │                                  │
│  ┌─────────────────────────────────────────────────────┐    │
│  │              Action Suggestion Engine                │    │
│  │  - Context → Action mapping                         │    │
│  │  - User preference learning                         │    │
│  │  - Frequency-based ranking                          │    │
│  │  - Time-of-day patterns                             │    │
│  └─────────────────────────────────────────────────────┘    │
│                           │                                  │
│  ┌─────────────────────────────────────────────────────┐    │
│  │              Agent Orchestrator                      │    │
│  │  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐   │    │
│  │  │ Google  │ │ Claude  │ │ OpenAI  │ │  MCP    │   │    │
│  │  │ Agent   │ │         │ │         │ │ Agents  │   │    │
│  │  └─────────┘ └─────────┘ └─────────┘ └─────────┘   │    │
│  └─────────────────────────────────────────────────────┘    │
│                                                              │
├─────────────────────────────────────────────────────────────┤
│                   Tauri Backend (Rust)                       │
│  - CGEvent tap for cursor tracking                           │
│  - NSWorkspace for app detection                             │
│  - Accessibility API for window info                         │
│  - Floating window management                                │
└─────────────────────────────────────────────────────────────┘
```

### Cursor Tracking Algorithm
```rust
struct BubblePosition {
    x: f64,
    y: f64,
    target_x: f64,
    target_y: f64,
}

impl BubblePosition {
    fn update(&mut self, cursor_x: f64, cursor_y: f64) {
        // Desired offset from cursor
        let offset_x = 60.0;
        let offset_y = 30.0;

        // Calculate target
        self.target_x = cursor_x + offset_x;
        self.target_y = cursor_y + offset_y;

        // Apply screen bounds
        self.target_x = self.target_x.clamp(0.0, screen_width - bubble_width);
        self.target_y = self.target_y.clamp(0.0, screen_height - bubble_height);

        // Smooth interpolation (lerp)
        let smoothing = 0.15;
        self.x += (self.target_x - self.x) * smoothing;
        self.y += (self.target_y - self.y) * smoothing;
    }

    fn in_dead_zone(&self) -> bool {
        // Check dock, menubar, other windows
        let dock_area = get_dock_frame();
        let menubar_area = get_menubar_frame();

        is_in_rect(self.x, self.y, dock_area) ||
        is_in_rect(self.x, self.y, menubar_area)
    }
}
```

### App Context Detection
```rust
fn get_app_context() -> AppContext {
    let workspace = NSWorkspace::shared();
    let active_app = workspace.frontmostApplication();

    let bundle_id = active_app.bundleIdentifier();
    let app_name = active_app.localizedName();

    // Get window title using Accessibility API
    let window_title = get_focused_window_title(&active_app);

    // Extract additional context based on app
    let extra_context = match bundle_id.as_str() {
        "com.google.Chrome" => extract_chrome_context(),
        "com.apple.mail" => extract_mail_context(),
        _ => None,
    };

    AppContext {
        bundle_id,
        app_name,
        window_title,
        extra_context,
    }
}
```

### Tech Stack
| Component | Technology | Rationale |
|-----------|------------|-----------|
| Framework | Tauri 2 | Existing, lightweight |
| Frontend | Solid.js | Fast, fine-grained reactivity |
| Backend | Rust | Performance critical for tracking |
| Cursor Tracking | CGEventTap | Low-level, efficient |
| App Detection | NSWorkspace | Native macOS API |
| Window Info | Accessibility API | Title, selection |
| Google Agent | ADK TypeScript | Official SDK |
| Storage | SQLite | Learning/preferences |

---

## User Experience Flow

### Passive Flow
```
1. User works normally
2. Bubble follows cursor (barely noticeable)
3. Subtle pulse when context suggests actions
4. User can ignore - never interrupts
```

### Quick Action Flow
```
1. User hovers over bubble
2. Action strip appears (200ms)
3. User clicks action or presses 1-5
4. Action executes
5. Result appears in mini-toast or expands panel
```

### Deep Interaction Flow
```
1. User clicks bubble
2. Panel expands with context summary
3. Shows smart suggestions based on current app/document
4. User can type custom command
5. AI responds with streaming output
6. User can execute suggested actions
7. Click away to collapse
```

### Cross-App Flow
```
1. User in Chrome, selects article text
2. Bubble pulses, suggests "Save to Docs"
3. User clicks, content saved
4. User switches to Docs
5. Bubble shows "Insert saved content?"
6. User clicks, content inserted
7. Seamless research → writing workflow
```

---

## Development Phases

### Phase 1: Cursor Engine (Weeks 1-3)
- [ ] Implement cursor tracking (60 FPS)
- [ ] Smart positioning algorithm
- [ ] Dead zone detection
- [ ] Smooth interpolation movement
- [ ] Basic bubble UI (dormant/aware states)

### Phase 2: Context Detection (Weeks 4-6)
- [ ] Active app detection
- [ ] Window title extraction
- [ ] Chrome URL detection
- [ ] Basic context → action mapping
- [ ] Quick action strip UI

### Phase 3: AI Integration (Weeks 7-9)
- [ ] Single AI provider (Claude)
- [ ] Basic actions (Summarize, Explain, Rewrite)
- [ ] Expanded panel interface
- [ ] Streaming responses
- [ ] Action execution

### Phase 4: Google Agent (Weeks 10-13)
- [ ] Google OAuth integration
- [ ] ADK TypeScript setup
- [ ] Google Docs context detection
- [ ] Google Sheets context detection
- [ ] Gmail context detection
- [ ] Calendar context detection
- [ ] Google-specific actions

### Phase 5: Learning & Polish (Weeks 14-17)
- [ ] Action frequency tracking
- [ ] User preference learning
- [ ] Multi-agent routing
- [ ] Cross-app clipboard
- [ ] Performance optimization
- [ ] Animation polish

### Phase 6: Launch (Weeks 18-20)
- [ ] Beta testing
- [ ] Documentation
- [ ] Marketing website
- [ ] Product Hunt launch

---

## UI Design Specifications

### Bubble Dimensions
| State | Size | Opacity |
|-------|------|---------|
| Dormant | 8px | 30% |
| Aware | 32px | 80% |
| Action Strip | 180x40px | 95% |
| Expanded | 320x280px | 98% |

### Following Behavior
| Property | Value |
|----------|-------|
| Offset from cursor | 60px right, 30px down |
| Smoothing factor | 0.15 (lerp) |
| Update rate | 60 FPS |
| Dead zone padding | 20px |

### Animations
| Animation | Duration | Easing |
|-----------|----------|--------|
| Dormant → Aware | 150ms | ease-out |
| Aware → Action Strip | 200ms | ease-out |
| Action Strip → Expanded | 250ms | ease-out-back |
| Collapse | 150ms | ease-in |
| Position update | Continuous | lerp(0.15) |

---

## Competitive Analysis

| Feature | CursorCompanion | Raycast | PopClip | Bartender |
|---------|-----------------|---------|---------|-----------|
| Cursor Following | ✅ | ❌ | ❌ | ❌ |
| Context Awareness | ✅ (Deep) | ✅ (Basic) | ✅ (Text only) | ❌ |
| Google Integration | ✅ | ✅ (Basic) | ❌ | ❌ |
| Learning Behavior | ✅ | ❌ | ❌ | ❌ |
| Always Available | ✅ | ❌ (needs shortcut) | ✅ (text only) | ❌ |
| Non-Intrusive | ✅ | ✅ | ✅ | ✅ |
| Multi-Agent | ✅ | ❌ | ❌ | ❌ |

### Unique Differentiators
1. **Cursor-following UX** - Completely novel interaction pattern
2. **Deep context awareness** - Knows what you're working on
3. **Learning system** - Gets better over time
4. **Cross-app memory** - Maintains context between apps

---

## Monetization Strategy

### Model: Freemium

| Tier | Price | Features |
|------|-------|----------|
| **Free** | $0 | Basic bubble, 5 actions, single AI, no Google |
| **Pro** | $10/mo | All features, all agents, Google integration |
| **Team** | $18/user/mo | Shared contexts, team actions, admin |

---

## Risks & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|
| Users find bubble annoying | Medium | High | Extensive customization, easy disable |
| Performance issues (60 FPS) | Medium | Medium | Rust backend, efficient algorithms |
| Context detection inaccurate | Medium | Medium | Fallback to generic actions |
| Privacy concerns (tracking) | Medium | High | Local-only, transparent, opt-in |
| Cursor jitter | Low | Medium | Smoothing algorithm, dead zones |

---

## Why This Plan

### Pros
- **Truly novel UX**: No one does cursor-following AI
- **Always available**: Zero activation friction
- **Context-aware**: Feels intelligent and helpful
- **Non-intrusive**: User controls engagement level
- **Cross-app workflows**: Unique capability

### Cons
- **Technical complexity**: Cursor tracking at 60 FPS
- **Potential annoyance**: Some users hate anything following cursor
- **Learning curve**: New interaction paradigm
- **Performance demands**: Continuous tracking
- **Platform limitations**: May not work on all apps

---

## Summary

**CursorCompanion** introduces a completely new interaction paradigm: an AI assistant that literally follows you around your screen. By being context-aware and always available (but never intrusive), it reduces the friction of AI assistance to near zero. The deep Google Agent integration means it's not just aware of what you're doing - it can actively help you do it better.

**Key Bet**: Users will embrace a well-designed cursor companion that enhances rather than interrupts their workflow.

---

## Next Steps

1. Prototype cursor tracking engine
2. Test performance at 60 FPS
3. Design minimal bubble UI
4. Implement app detection
5. User research on cursor-following tolerance
6. Build context → action mapping system
