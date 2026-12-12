# Design and experience standards

Use for the affected interface; this is not an instruction to redesign an app.
Existing product tokens and Windows Fluent/Android Material conventions take
priority over generic styling or supplemental Apple HIG advice.

For editable previews, share UI fields across editors and keep the save
command scoped to the preview owner. Mark contextual existing items
read-only from renderer through gesture dispatch. Apply the
[Todorbit draft preview rule](../../../../docs/UI_DESIGN_SYSTEM.md).

## UX Necessity Review

For every screen, major component or workflow created/evaluated, ask:

1. Is this element necessary?
2. Does the user need this information right now?
3. Can the app safely handle this automatically?
4. Can two redundant steps be combined?
5. Can the feature work with fewer decisions?
6. Is the terminology understandable to an ordinary user?
7. Can advanced details be hidden until needed?
8. Does the screen prioritize the user's actual goal?
9. Is there a simpler design preserving all necessary functionality?
10. Would removing or simplifying this element improve the experience?

Record the outcome proportionally: a short rationale suffices for a local fix.
Prefer sensible defaults, contextual help, one clear primary action and
progressive disclosure. Preserve legitimate advanced controls and safety
acknowledgments. Automate only where supported by actual domain/platform rules;
never silently complete/reschedule tasks, choose conflicts, delete data or change
encryption. Avoid adding explanatory prose when clearer controls solve the cause.

## Hierarchy and tokens

Inspect the existing design system and shared consumers before local styling.

| Role | Treatment and inspection |
| --- | --- |
| Page title | Highest relevant heading; name the current destination, not a paragraph |
| Section/subsection | Consistent heading tokens/semantic headers; spacing groups related controls |
| Field label | Persistent, concise, associated with the control; distinct from entered value |
| Primary content | Readable body/item role; strong enough for the screen's main job |
| Supporting description | Secondary semantic foreground, shorter measure and lower emphasis |
| Metadata/caption | Quieter size/weight, still legible and accessible; full identity available |
| Disabled text | Explain unavailable capability where needed; do not rely on faintness alone |
| Error/warning | Actionable text and icon/state in addition to color; preserve user input |

Do not make all dark-mode text bright white, or solve hierarchy by enlarging or
accenting everything. Measure actual composited contrast after lowering emphasis.
Reuse typography, spacing, surface/elevation, border/radius, icon, control, dialog,
focus, status and motion tokens. Introduce a token only for a stable shared role.
Avoid redundant nested cards, arbitrary offsets and decorative abstractions.
Compare normal, hovered, focused, selected, pressed, disabled and pending states.

Todorbit: `app_theme.dart` owns semantic text and palette-derived surfaces;
`AppSpacing` and `AppLayout` define logical rhythm, breakpoints, and container sizes;
`AppModalShell` / `showAppModal` provide bounded responsive dialogs;
`TodorbitThemeTokens` extends `ThemeData` with semantic status/priority tokens;
`SettingsSection`, `SettingsHelperText`, `StatusNotice`, anchored selectors and dialog
action bars already exist. In forms and editors, provide in-place field validation
via `errorText` on the input control rather than relying exclusively on disconnected
SnackBars. Preserve Todorbit's neutral/teal defaults and users' saved palettes.
Use the [Batch 1 presentation rules](../../../../docs/UI_DESIGN_SYSTEM.md#batch-1-presentation-rules)
for task dates, save timing, truncation and adaptive editor layout.
Native widget mappings are separate consumers of the same palette, not proof that
Flutter styling propagates there.

## Interaction integrity over cosmetics

An attractive interface is fundamentally defective if interactions are incorrect,
inaccessible, or inconsistent. Never prioritize visual polish over working gestures,
responsive controls, or keyboard operability.

### 1. Calendar, canvas & gesture standards
- **Viewport-Relative Auto-Scroll**: Distance calculations during card drag MUST be computed relative to the scrollable viewport (`localInColumn.dy - scroller.offset`), never relative to the picked-up card. Auto-scroll triggers strictly within a 48px margin of viewport edges with smooth periodic ticking (30ms).
- **Cross-Day Drag & Drop**: Dragging in multi-day time grids (Week view) must resolve horizontal pointer coordinates across all visible day columns, render live ghost preview on the candidate column, and atomically commit new date and time upon drop.
- **Edge Resizing**: Start time (top edge) and end time (bottom edge) resize handles must enforce minimum item duration (15 min) and clamp cleanly to configured timeline bounds.
- **Month View Drag Hitboxes & Mobile Touch Protection**: The entire visible card body (10% to 90% width) must respond to dragging via `HitTestBehavior.opaque`. On mobile platforms (Android/iOS), card dragging must adapt to `LongPressDraggable` (250ms delay, haptics) with clamping scroll physics, allowing smooth touch scrolling across month rows without accidental drag triggers. On desktop, cards retain immediate pointer `Draggable`.
- **Keyboard Zoom & Scroll Physics Isolation**: Pointer wheel events with <kbd>Ctrl</kbd> pressed must switch calendar view modes (Day ↔ Week ↔ Month) with transition debouncing (350ms) while completely suppressing timeline scrolling via dedicated `CalendarScrollPhysics.shouldAcceptUserOffset`.
- **Toolbar & History Ergonomics**: History operations (<kbd>Ctrl</kbd>+<kbd>Z</kbd>, <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Z</kbd>, <kbd>Ctrl</kbd>+<kbd>Y</kbd>) must bind reactively via `ListenableBuilder` to history availability (`canUndo`/`canRedo`) and bypass when focused on an `EditableText` input field. Related actions (Undo, Redo, divider, presentation switch) must group into an atomic pill container to prevent wrapping glitches.
- **Feedback & Notifications**: Reversible actions must present compact floating notifications (max width 420px on desktop) auto-dismissing after 4 seconds and replacing prior notices without stacking banners over content.

### 2. Native Windows & Android widget standards
- **Windows Companion (`WidgetDateNavigation`)**: Earlier/later navigation buttons must provide at least 32×32 logical pixel hit targets, use vector chevron rendering (`DrawCalendarArrow`), and display Fluent hover and pressed rounded outlines using `palette.Accent`.
- **Android Launcher Widgets (`RemoteViews`)**: Touch targets must measure at least 48dp, adapt to launcher theme variants, and preserve navigation to specific app destinations.

### 3. Dual-platform entry points and parity rule
- **Desktop vs Mobile Divergence**:
  - Desktop workspace mounts `CalendarView` (`lib/features/calendar/calendar_view.dart`).
  - Android mobile shell mounts `MobileCalendar` (`lib/features/mobile/mobile_calendar.dart`).
- **Core Requirements**:
  1. Shared core functionality MUST be evaluated for both platforms.
  2. Platform-specific interfaces may differ to support mouse/keyboard precision versus touch ergonomics.
  3. Changes to desktop calendar widgets must NOT be represented as Android functionality without verifying the Android navigation path.
  4. Tests using an Android target platform inside a desktop calendar widget do NOT prove that the production Android UI exposes that widget.
  5. When adding a shared feature, identify both platform entry points and record parity or intentional exclusions.

### 4. Coherent visual states, pointer lifecycle & hierarchy conventions
- **Restrained Hover vs Keyboard Focus**: Hover overlays must be subtle (alpha ~0.04) and never make an interactive row dramatically brighter than surrounding background surfaces. Keyboard focus must be distinct, visible, and high-contrast (accent/primary outline or alpha ~0.14 overlay).
- **Pointer Cancellation & Window Deactivation Lifecycle**: Windows screenshot capture (<kbd>Win</kbd>+<kbd>Shift</kbd>+<kbd>S</kbd>), <kbd>Alt</kbd>+<kbd>Tab</kbd>, or OS mouse capture transfer cause focus loss without pointer-up or pointer-exit events. Applications must route through pointer cancellation (`PointerCancellationScope`) on `AppLifecycleState.inactive` to cancel active pointers and clear hovered devices, preventing stuck highlight and blinding hover rectangles upon resumption.
- **Consistent List and Row Geometry**: Recurring task groups, parent tasks, and ordinary task cards must share identical outer margins (`EdgeInsets.only(bottom: 8)` desktop, `EdgeInsets.symmetric(horizontal: 16, vertical: 4)` mobile) and corner radii (`BorderRadius.circular(12)`). Recurring task headers must not be narrower or wider than sibling task rows.
- **Parent/Subtask Visual Hierarchy (No Detached Subtasks)**: Never wrap individual subtasks in heavy standalone cards. Subtasks must be indented cleanly (24dp), visually connected via a subtle start border/line, and provide an integrated expand/collapse toggle badge on the parent item. Subtasks retain full independent action capabilities (completion checkbox, timer, edit/delete actions) while clearly communicating child status.
- **Destructive Confirmation Semantics**: Modals confirming destructive or irreversible changes (Permanent Deletion, Moving to Trash, Purging Resources) must explicitly use error color on the confirmation action (`FilledButton.styleFrom(backgroundColor: error, foregroundColor: onError)`), explain actual data consequences clearly, and default to safe Cancel/<kbd>Esc</kbd>.
- **Shared Files & Local-Only Retention Clarity**: When files or resources are staged locally without cloud synchronization or SQLite snapshot backup, the UI must explicitly indicate on-device locality and avoid misleading claims of cross-device availability until attached to persisted records.

## Platform and accessibility acceptance

- Windows: compact mouse/keyboard layout, visible focus, scoped shortcuts,
  context menus, resize and work-area/DPI-aware owned popups. Keep native widget
  shell/input behavior and stored placement. Observe actual OS behavior separately.
- Android: Material/touch expectations, at least 48 logical-pixel touch targets
  where applicable, safe/IME insets, Back and gesture navigation, rotation,
  TalkBack, font scaling and process recreation. Equivalent outcomes need not
  have identical desktop/mobile layouts.
- Apply relevant WCAG 2.2 AA principles and native guidance: normal text 4.5:1,
  large text 3:1, required component/state identification generally 3:1 (observe
  exceptions). CSS target criterion 24x24 with spacing/exceptions is distinct
  from Android's 48dp target recommendation. Never substitute one unit for another.
- Check text scaling/reflow, names/roles/values, reading/focus order, keyboard
  operation, visible unobscured focus, non-color states, error association/recovery,
  reduced motion, customized/high-contrast themes and supported RTL/mixed text.
  Do not disable scaling or hide essential actions to satisfy geometry tests.
- Use current primary sources in [Sources](sources.md) when implementation
  depends on evolving APIs. Automated semantics/contrast checks, visual inspection
  and real assistive technology establish different evidence. No full compliance
  claim without sufficient coverage.

## 5. UX acceptance & interaction quality standards

Apply the standards relevant to the affected journey. Select verification that exercises the changed behavior:

1. **Interaction feedback and responsiveness**: Every user-initiated action (including OS drag-and-drop and async file/network operations) must have immediate visible recognition, acceptance/rejection feedback, a processing indicator for noticeable work, and automatic completion/opening without requiring an unrelated click, focus change, or screen switch. On desktop, unfocused (`AppLifecycleState.inactive`) windows must still process dropped files immediately.
2. **Predictable layout stability**: Switching tabs, selection states, filters, documents, or content must never shift, wrap, or resize unrelated controls. Reserve space for selected-state indicators (e.g., disable dynamic checkmarks on selector chips or keep fixed button labels) and constrain dynamic content consistently across window sizes and text scales.
3. **Semantic visual differentiation**: Distinct entities and states (existing vs proposed, selected vs unselected, valid vs invalid, warning vs blocking error, active vs completed, imported vs skipped) must be perceptually distinguishable at a glance in actual rendered UI—not merely represented by different code paths, icons, or faint tints.
   - Verify visual differentiation under the least colorful supported theme, including monochrome and neutral themes (such as `Graphite Neutral Silver`).
   - Do not rely exclusively on the user-selected accent color for critical semantic distinctions; introduce or reuse dedicated semantic theme tokens with accessible light and dark variants.
   - Supplement color with non-color indicators (icons, badges, borders, labels) while ensuring surface/border contrast itself is unmistakably clear.
4. **Hierarchical structure, attached metadata & action proximity**:
   - Hierarchical data interfaces must visibly communicate parent-child relationships through grouping, meaningful indentation, vertical guide lines, typography, and distinct container styling.
   - Metadata (dates, priorities, dependencies, status, issues) must remain visually attached inside or beside its corresponding entity rather than detached below separators.
   - Keep contextual menus and row actions visually close to their associated content on wide desktop layouts (using bounded reading/content rails rather than pushing actions to the far edge of a 1400px+ window).
5. **Desktop dimension & rendered visual inspection**:
   - Evaluate desktop components at their actual rendered desktop dimensions (both maximized and smaller window widths), not only compact mobile-sized widget tests.
   - Visual acceptance requires inspecting actual rendered output (`dev screenshot` or live captures) whenever feasible; widget tree structure and geometry tests alone do not establish visual quality.
6. **Confirmation discipline**: Do not show a confirmation dialog simply because an action closes a form or navigates back. Editors must implement dirty-state detection: close immediately when clean/unchanged, and prompt only when unsaved user edits or destructive/irreversible actions are at risk.
7. **Actionable errors, clear consequences & workflow friction**: Separate blocking errors, decision-optional warnings, and informational notices. Every actionable issue must state the affected item, cause, consequence, and direct inline resolution controls. New interfaces must provide a clear primary action and concise summary of what will happen (e.g., item counts and readiness) before committing. Walk through the primary journey to eliminate empty full-screen completion pages and unnecessary clicks.
8. **Context-preserving navigation**: Never silently filter down to a single item or hide surrounding context without explaining why, showing the active issue/action, and providing an obvious return path (e.g., "Back to issues" / "Show all items") while preserving prior filters and scroll position.
9. **Documentation and code viewer quality**: Instructions, schemas, and examples must use stable left-aligned layouts, monospace code containers with preserved indentation and horizontal/vertical scrolling, and reliable full-document copy actions.
10. **Functional tests versus UX acceptance & cross-platform consistency**: Automated unit/widget passes do not prove UX acceptance. Pair functional checks with a proportional UX review of discoverability, responsiveness, visual clarity, hierarchy, error recovery, layout stability, and workflow friction—and verify desktop OS interactions natively while preserving Android/mobile ergonomics without imposing desktop-only drag-and-drop on Android.
11. **Central theme integration & legacy theme compatibility**: Never leave feature-specific semantic colors hardcoded outside the central theme system. Integrate new semantic colors (e.g., `info`) into the canonical `ThemePalette` / `ThemeCustomization` model, JSON import/export/sync normalization (with light/dark fallback defaults so older saved and exported themes remain valid when the new key is absent), customization picker, preview cards, undo/redo, and `TodorbitThemeTokens.fromPalette`.
12. **Opaque sticky dialog headers/footers & scroll-range inspection**: Scrollable modal dialogs must separate a non-scrolling opaque header, an `Expanded(child: ClipRect(child: ...))` independently scrollable body, and a non-scrolling opaque footer (`Cancel` / primary action). Avoid scroll-edge gradient overlays or `ListTile.tileColor` painting on the ancestor `Dialog` `Material` where content can bleed behind or cast gradients across footer controls. Verify rendered captures at the top, middle, and bottom of the scroll range.
