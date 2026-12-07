# Feature Specification: Keyboard Focus for the Always-Visible Card

**Feature Branch**: `002-keyboard-focus`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Amend FR-004: keyboard focus is acquired only by clicking the card. While focused, Left/Right or Ctrl+Tab switch tabs, the search field accepts typing, and Escape releases focus. Update the related acceptance scenario."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Keyboard Access to the Desktop Card (Priority: P1)

A user wants keyboard access to the always-visible Docker card without the card taking global
keyboard focus.

The user clicks the card, focuses its search field, moves between tabs with the keyboard, types to
filter, and presses Escape to hand focus back to the desktop.

**Why this priority**: Preserves the constitution's keyboard-first interaction while keeping the
card a passive, always-visible surface.

**Independent Test**: With the card visible, click to focus, switch tabs via Left/Right or Ctrl+Tab,
type in the search field, press Escape; focus behavior is correct and card visibility is unchanged.

**Acceptance Scenarios**:

1. **Given** the card is visible, **When** the user clicks the card, **Then** keyboard focus is
   acquired only for the card's search field.
2. **Given** the search field is focused, **When** the user presses Left/Right (or Ctrl+Tab), **Then**
   the tab switches with a visible focus indicator.
3. **Given** the search field is focused, **When** the user presses Escape, **Then** keyboard focus
   returns to the desktop.
4. **Given** the card is visible, **When** the user interacts without clicking, **Then** no keyboard
   focus is acquired by the card.

### Edge Cases

- **Escape while unfocused**: no action; focus is not held by the card.
- **Ctrl+Tab while focused**: switches tab with the same visible focus indicator.
- **Click outside the card while focused**: focus release semantics without changing visibility.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The card MUST acquire keyboard focus only through an explicit user click and only for
  the search field.
- **FR-002**: While the search field is focused, Left/Right or Ctrl+Tab MUST switch tabs in a stable
  order with a visible focus indicator.
- **FR-003**: While the search field is focused, it MUST accept typing; typing MUST filter the active
  tab.
- **FR-004**: While the search field is focused, Escape MUST release keyboard focus to the desktop.
- **FR-005**: The card MUST NOT expose global keyboard navigation or a keybind that focuses the card;
  keyboard interaction is limited to the focused mode.

### Key Entities *(include if feature involves data)*

- **Card**: always-visible desktop surface; owns placement and visibility; MUST NOT gain keyboard
  focus without an explicit click.
- **SearchField**: the only keyboard-focusable element; accepts typing and participates in focused
  tab switching.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: While the search field is focused, 100% of tab switches performed with Left/Right or
  Ctrl+Tab are applied with a visible focus indicator within one interaction.
- **SC-002**: Pressing Escape while focused returns keyboard focus to the desktop within one
  interaction; card visibility is unchanged.
- **SC-003**: While unfocused, the card MUST NOT acquire keyboard focus.

## Assumptions

- The card remains a passive always-visible surface (Constitution Principle X; FR-031 through FR-033
  of the parent dockbar feature).
- The desktop environment delivers standard handling for Left/Right and Ctrl+Tab key events.
- Escape is delivered as a key event while the card holds keyboard focus.

## Notes

- This specification amends FR-004 of the `001-dockbar-card` feature; the amendment text is recorded
  here until the parent feature is re-planned.
