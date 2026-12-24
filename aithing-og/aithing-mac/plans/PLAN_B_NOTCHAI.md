# Plan B: NotchAI - Dynamic Notch/Menubar AI Assistant

## Vision Statement
**"Your AI lives in the notch"**

Transform the MacBook notch (and menubar for non-notch Macs) into a living AI assistant that expands on demand, shows proactive suggestions, and provides instant access to Google Agent workflows - always visible, always ready.

---

## Inspiration

The MacBook notch is wasted real estate. Apps like **NotchNook** and **Dynamic Island** on iPhone have proven users love ambient, always-available UI. NotchAI turns this dead space into your most powerful productivity tool.

---

## Target Users

| Segment | Why They'll Love It | Key Workflows |
|---------|---------------------|---------------|
| **Mac Power Users** | Always visible, no activation needed | Quick commands, clipboard AI |
| **Meeting Heavy Workers** | Live meeting notes, action items | Calendar integration, follow-ups |
| **Google Workspace Users** | Real-time workspace awareness | Docs, Sheets, Calendar automation |
| **Multitaskers** | Persistent AI without window management | Quick lookups, calculations |

---

## Core Concept

### The Notch States

```
┌─────────────────────────────────────────────────────────────┐
│  STATE 1: Idle (Ambient)                                     │
│  ┌──────────────────────────────────────────────────────┐   │
│  │                    [  🔮  ]                           │   │
│  └──────────────────────────────────────────────────────┘   │
│  - Small glowing orb in notch                               │
│  - Subtle pulse when suggestions available                  │
│  - Shows notification dots for pending items                │
└─────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────┐
│  STATE 2: Hover/Quick Access                                 │
│  ┌──────────────────────────────────────────────────────┐   │
│  │         [📅 3 events] [✉️ 2] [🔮 Ask AI]            │   │
│  └──────────────────────────────────────────────────────┘   │
│  - Expands on hover to show quick stats                     │
│  - Calendar events, unread emails, pending tasks            │
│  - Click "Ask AI" to expand fully                           │
└─────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────┐
│  STATE 3: Expanded (Full Interface)                          │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  ┌─────────────────────────────────────────────────┐ │   │
│  │  │  🔮 NotchAI                              [−][×] │ │   │
│  │  ├─────────────────────────────────────────────────┤ │   │
│  │  │  What can I help you with?                      │ │   │
│  │  │                                                 │ │   │
│  │  │  ┌─────────────────────────────────────────┐   │ │   │
│  │  │  │ Ask anything or try:                    │   │ │   │
│  │  │  │ • "Schedule meeting with John"          │   │ │   │
│  │  │  │ • "Summarize my last email"            │   │ │   │
│  │  │  │ • "What's on my calendar today?"       │   │ │   │
│  │  │  └─────────────────────────────────────────┘   │ │   │
│  │  │                                                 │ │   │
│  │  │  [────────────────────────────────] [Send]     │ │   │
│  │  └─────────────────────────────────────────────────┘ │   │
│  └──────────────────────────────────────────────────────┘   │
│  - Full AI chat interface                                    │
│  - Drops down from notch with smooth animation              │
│  - Suggested actions based on context                        │
└─────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────┐
│  STATE 4: Proactive Alert                                    │
│  ┌──────────────────────────────────────────────────────┐   │
│  │    [⚠️ Meeting in 5 min: "Q4 Review" - Join Now]     │   │
│  └──────────────────────────────────────────────────────┘   │
│  - Expands automatically for important notifications        │
│  - Meeting reminders, deadline alerts, AI suggestions       │
│  - Quick action buttons (Join, Snooze, Dismiss)            │
└─────────────────────────────────────────────────────────────┘
```

---

## Feature Breakdown

### Tier 1: Core Features (MVP)

#### 1.1 Notch Integration
- Seamlessly wraps around MacBook notch
- Fallback to menubar for non-notch Macs
- Smooth expand/collapse animations (300ms)
- Respects system appearance (light/dark)

#### 1.2 Quick Stats Bar (Hover State)
| Stat | Source | Action on Click |
|------|--------|-----------------|
| 📅 Events | Google Calendar | Show today's agenda |
| ✉️ Unread | Gmail | Show email summaries |
| ✅ Tasks | Google Tasks | Show pending tasks |
| 📄 Recent | Google Docs | Recent documents |
| 🔮 AI | - | Expand to full interface |

#### 1.3 Full AI Interface
- Command input with natural language
- Streaming responses
- Action buttons for Google Agent operations
- Conversation history (last 5 exchanges)
- Quick action chips

#### 1.4 Global Hotkey
- `Cmd + J` - Toggle notch expansion
- `Cmd + Shift + J` - Voice input mode
- `Escape` - Collapse

---

### Tier 2: Google Agent Integration

#### 2.1 Proactive Awareness
```
NotchAI monitors your Google Workspace and surfaces relevant info:

Morning Brief (8 AM):
"Good morning! You have 4 meetings today, 3 unread important emails,
and 2 tasks due. Want me to summarize?"

Before Meeting (5 min):
"Your 'Q4 Review' meeting starts in 5 minutes.
I've prepared a summary of the relevant docs. [View] [Join]"

End of Day (5 PM):
"You completed 5 tasks today. 2 remain for this week.
Should I draft status update email?"
```

#### 2.2 Natural Language Commands
| Command | Google Agent Action |
|---------|---------------------|
| "Schedule lunch with Sarah next week" | Creates calendar event, sends invite |
| "What's on my calendar tomorrow?" | Shows tomorrow's agenda |
| "Email John about the project update" | Drafts email in Gmail |
| "Add task: Review PR by Friday" | Creates Google Task |
| "Summarize the Q3 report doc" | Reads and summarizes Google Doc |
| "What did I miss in my last 5 emails?" | Summarizes recent emails |

#### 2.3 Meeting Assistant
```
During Meeting Mode:
- Shows current meeting info in notch
- Quick actions: "Add note", "Create task", "Extend meeting"
- Post-meeting: Auto-summarize, extract action items
```

---

### Tier 3: Advanced Features

#### 3.1 Live Transcription (Premium)
- Uses macOS audio capture
- Real-time meeting transcription
- AI-generated meeting notes
- Auto-create action items

#### 3.2 Smart Clipboard
- Monitor clipboard (opt-in)
- Suggest actions based on copied content
- "I noticed you copied an address. Want me to get directions?"

#### 3.3 Focus Modes
| Mode | Behavior |
|------|----------|
| **Focus** | Minimal notifications, only urgent alerts |
| **Meeting** | Meeting-specific actions, transcription |
| **Research** | Quick lookups, clipboard monitoring |
| **Off** | Only manual activation |

#### 3.4 Widgets (Pinned Info)
```
Pin frequently accessed info to quick view:
- Weather
- Stock prices
- Project status
- Custom metrics from Google Sheets
```

#### 3.5 Multi-Agent Selection
```
┌──────────────────────────────────┐
│ Choose your agent:               │
│ ┌────┐ ┌────┐ ┌────┐ ┌────┐    │
│ │ G  │ │ C  │ │ O  │ │ +  │    │
│ │gle │ │lau │ │pen │ │MCP │    │
│ └────┘ └────┘ └────┘ └────┘    │
│ Google  Claude OpenAI  Custom   │
└──────────────────────────────────┘
```

---

## Technical Architecture

### System Overview
```
┌─────────────────────────────────────────────────────────────┐
│                       NotchAI App                            │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌─────────────────────────────────────────────────────┐    │
│  │                  Notch UI Layer                      │    │
│  │  ┌─────────┐  ┌─────────┐  ┌─────────────────────┐  │    │
│  │  │ Ambient │→ │  Hover  │→ │      Expanded       │  │    │
│  │  │  State  │  │  State  │  │       State         │  │    │
│  │  └─────────┘  └─────────┘  └─────────────────────┘  │    │
│  └─────────────────────────────────────────────────────┘    │
│                           │                                  │
│  ┌─────────────────────────────────────────────────────┐    │
│  │              Proactive Engine                        │    │
│  │  - Calendar polling (every 1 min)                   │    │
│  │  - Email monitoring (push notifications)            │    │
│  │  - Task deadline tracking                           │    │
│  │  - Context awareness (active app detection)         │    │
│  └─────────────────────────────────────────────────────┘    │
│                           │                                  │
│  ┌─────────────────────────────────────────────────────┐    │
│  │               Agent Orchestrator                     │    │
│  │  ┌───────────┐ ┌───────────┐ ┌───────────────────┐  │    │
│  │  │  Google   │ │  Claude   │ │   Custom MCP      │  │    │
│  │  │  Agent    │ │  Agent    │ │   Agents          │  │    │
│  │  │  (ADK)    │ │           │ │                   │  │    │
│  │  └───────────┘ └───────────┘ └───────────────────┘  │    │
│  └─────────────────────────────────────────────────────┘    │
│                                                              │
├─────────────────────────────────────────────────────────────┤
│                   Tauri Backend (Rust)                       │
│  - Window positioning (notch coordinates)                    │
│  - Mouse tracking (hover detection)                          │
│  - Global shortcuts                                          │
│  - OAuth token management                                    │
│  - Background polling service                                │
└─────────────────────────────────────────────────────────────┘
```

### Notch Positioning Logic
```rust
fn get_notch_position() -> (i32, i32, i32, i32) {
    let screen = NSScreen::main();
    let frame = screen.frame();

    // MacBook notch dimensions (approximate)
    let notch_width = 180;
    let notch_height = 32;

    let x = (frame.width / 2) - (notch_width / 2);
    let y = frame.height - notch_height;

    (x, y, notch_width, notch_height)
}

fn expand_from_notch(target_height: i32) {
    // Animate window expansion downward from notch
    animate_window(
        current_position,
        Position { y: notch_y - target_height },
        Duration::ms(300),
        EaseOutCubic
    );
}
```

### Tech Stack
| Component | Technology | Rationale |
|-----------|------------|-----------|
| Framework | Tauri 2 | Existing infrastructure |
| Frontend | Svelte | Smooth animations, small bundle |
| Backend | Rust | System integration |
| Notch Detection | CoreGraphics | Native display info |
| Google Integration | ADK TypeScript | Official SDK |
| Background Service | Rust async | Efficient polling |
| Storage | SQLite + Tauri Store | Structured data + settings |

---

## User Experience Flow

### Passive Mode (Always On)
```
1. User works normally
2. NotchAI shows subtle indicator
3. Hover over notch → Quick stats appear
4. Proactive alert when meeting soon
5. Click or hotkey to expand
```

### Active Query
```
1. User presses Cmd+J
2. Notch expands smoothly (300ms)
3. Input field focused, ready for typing
4. User types: "What meetings do I have tomorrow?"
5. Response streams in
6. User clicks action or presses Escape to collapse
```

### Proactive Alert
```
1. Google Agent detects upcoming meeting (5 min)
2. Notch gently pulses
3. Auto-expands with meeting info
4. Shows: Meeting name, attendees, join button, related docs
5. User clicks "Join" or "Snooze 2 min"
```

---

## Development Phases

### Phase 1: Notch Foundation (Weeks 1-3)
- [ ] Detect notch presence and position
- [ ] Create notch-anchored window
- [ ] Implement hover detection
- [ ] Basic expand/collapse animations
- [ ] Fallback menubar mode for non-notch Macs

### Phase 2: Quick Stats & UI (Weeks 4-6)
- [ ] Google OAuth integration
- [ ] Calendar events polling
- [ ] Email count polling
- [ ] Tasks count polling
- [ ] Quick stats bar UI
- [ ] Full expanded interface

### Phase 3: Google Agent Commands (Weeks 7-10)
- [ ] Natural language command parsing
- [ ] Calendar event creation
- [ ] Task creation
- [ ] Email drafting
- [ ] Document summarization
- [ ] Multi-turn conversations

### Phase 4: Proactive Features (Weeks 11-14)
- [ ] Meeting countdown alerts
- [ ] Deadline reminders
- [ ] Morning/evening briefings
- [ ] Smart suggestions based on context
- [ ] Notification management

### Phase 5: Advanced & Polish (Weeks 15-18)
- [ ] Multi-agent selection
- [ ] Custom MCP agents
- [ ] Focus modes
- [ ] Widgets/pinned info
- [ ] Performance optimization
- [ ] Animation polish

### Phase 6: Launch (Weeks 19-20)
- [ ] Beta testing
- [ ] Documentation
- [ ] Marketing website
- [ ] Product Hunt launch

---

## UI Design Specifications

### Notch Dimensions
| State | Width | Height |
|-------|-------|--------|
| Ambient | 180px (notch) | 32px |
| Hover | 400px | 40px |
| Expanded | 420px | 380px |
| Alert | 380px | 80px |

### Animation Timing
| Animation | Duration | Easing |
|-----------|----------|--------|
| Hover expand | 200ms | ease-out |
| Full expand | 300ms | ease-out-cubic |
| Collapse | 200ms | ease-in |
| Alert appear | 400ms | spring |

### Color Palette
```css
:root {
  --notch-bg: rgba(0, 0, 0, 0.85);
  --notch-bg-hover: rgba(0, 0, 0, 0.92);
  --accent: #007AFF;
  --text-primary: #FFFFFF;
  --text-secondary: rgba(255, 255, 255, 0.7);
  --border: rgba(255, 255, 255, 0.1);
  --glow: rgba(0, 122, 255, 0.4);
}
```

---

## Competitive Analysis

| Feature | NotchAI | NotchNook | Raycast | Bartender |
|---------|---------|-----------|---------|-----------|
| Notch Integration | ✅ | ✅ | ❌ | ❌ |
| AI Assistant | ✅ | ❌ | ✅ | ❌ |
| Google Workspace | ✅ (Deep) | ❌ | ✅ (Basic) | ❌ |
| Proactive Alerts | ✅ | ❌ | ❌ | ❌ |
| Multi-Agent | ✅ | ❌ | ❌ | ❌ |
| Always Visible | ✅ | ✅ | ❌ | ✅ |
| Price | $8/mo | $25 (once) | $12/mo | $16 (once) |

### Unique Differentiators
1. **Only AI-powered notch app** - No competition in this space
2. **Proactive, not reactive** - Anticipates your needs
3. **Deep Google integration** - Actually performs actions, not just shows info
4. **Always visible** - No activation friction

---

## Monetization Strategy

### Model: Freemium

| Tier | Price | Features |
|------|-------|----------|
| **Free** | $0 | Notch UI, basic stats, 10 AI queries/day |
| **Pro** | $8/mo | Unlimited AI, proactive alerts, all Google features |
| **Team** | $14/user/mo | Shared templates, admin controls, team insights |

---

## Risks & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|
| Apple blocks notch access | Low | Critical | Menubar fallback ready from day 1 |
| Future Macs remove notch | Medium | High | Design works as floating window too |
| Battery drain from polling | Medium | Medium | Smart polling intervals, user controls |
| User finds it distracting | Medium | Medium | Comprehensive notification controls |

---

## Why This Plan

### Pros
- **Novel UX**: No one owns the "AI in the notch" space
- **Always visible**: Zero activation friction
- **Proactive**: Feels like a real assistant
- **Clear upgrade path**: Free to paid is obvious

### Cons
- **Mac-only appeal**: Notch only on MacBooks
- **Potential Apple restrictions**: Notch area is sensitive
- **Higher complexity**: Proactive features need careful tuning
- **Battery concerns**: Always-on monitoring

---

## Summary

**NotchAI** transforms the MacBook's notch from dead space into a living AI assistant. By being always visible and proactively surfacing relevant information, it reduces the friction of AI assistance to zero. Deep Google Agent integration means it's not just showing you information - it's actively helping you manage your work.

**Key Bet**: Users will love an AI assistant that's always visible and proactive, rather than one they have to remember to activate.

---

## Next Steps

1. Prototype notch positioning and hover detection
2. Design animation system for expand/collapse
3. Build Google OAuth flow
4. Create proactive alert system architecture
5. User research on notification preferences
