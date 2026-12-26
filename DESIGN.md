# AutoSay - look and layout rules

The settings window is an Operate surface: a player opens it, sets who AutoSay talks to and how, sees what will be said, and leaves. The look is dark, flat and quiet; gold marks titles, the page in use and the one main button. This file describes the windows as they are; change it when a correction changes the look.

## Source of truth

Colors, borders and spacing come from the LibVelvet-1.0 copy in `Libs/` (`Tokens.lua`). Gap is 8, padding 12, borders are 1 px flat. The only other colors are the chat colors in the example lines, class colors in a tooltip, the grey of a tag, and the green and orange of the Simulation status.

## Settings window

- 700 x 640, one size, movable, one scrolling column. Menu on the left: Quick setup, Style, Behaviour, Group, Guild, Mythic+, Profiles, Simulation. Phrase lists stand under their page, indented and grey.
- Guild, Mythic+ and Simulation are in the menu only while they are on. When the page shown goes away, Quick setup comes up.
- A box is one subject: title, a line under it, then the controls. A short count or state may stand at the right of the title.
- The footer has "Made in Ukraine" in the bottom left corner, under the menu, and the result of the last action beside it, in line with the page. The result goes away with a change of page or profile.
- A question opens inside the window, over a dark shade. It is asked before a main style replaces the ticks, before Reset to defaults (Behaviour and Profiles pages), before another profile is copied over the one in use and before a profile is deleted. Escape answers Cancel; the next Escape closes the window.

## Controls

- A checkbox with a dash is on in part: some chats or some phrases have it. A click on it clears it.
- A control that cannot work now stays in place, clearly dimmed with its label. The reason is written near it in the tick color: on a list page right under the title of the phrases. While the addon is off, every page but Quick setup starts with that reason.
- A cell of a grid that has no control shows a dash.
- What a player needs to know is visible text; a tooltip only adds detail.
- A mistake in an input is named right under the input, and the typed text stays.
- An explanation is a sentence with a full stop. It stands under its control, indented to the label.

## Phrase lists

- Order: when to talk (only guild), own lines, ready-made phrases.
- "Selected" is the first view. A line unticked there stays until the page is opened again, so a wrong click can be undone.
- "All" has a heading per style with its count, Enable all and Disable all. A search shows one flat list with the style behind each line, across the whole pool.
- The star is there only while "Ask before sending" is on: it puts the line on the panel as a quick button.

## Example lines

Quick setup ends with the lines other people would see, in chat colors, one per moment. They come from the same pools and rules as real messages. An empty pool is named in the tick color, not hidden.

## Small windows

The Ask before sending panel, What's new and the session log use the same tokens. In the panel Send is the only gold button. The panel waits for a click, so it stands above the other windows: it is in the DIALOG strata, they are in HIGH.

## Copy

Short and plain: chat, line, phrase, style, tick. No "pool", "trigger grid" or "bundle" in a window.
