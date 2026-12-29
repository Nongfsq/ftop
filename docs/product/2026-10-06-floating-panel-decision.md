# Decision: native floating panel, glass style

Status: approved by the owner on 2026-10-06 ("就这样吧 … 设计稿就这边结束了").
Requirement IDs refer to docs/intent/2026-10-05-ftop-intent.md.

## Decision

ftop is a native macOS floating panel, not a terminal UI. The `ftop` command opens
it (R10). The btop fork is retired.

## Why not the alternatives

| Option | Rejected because |
| --- | --- |
| Keep modifying btop | Fixed box layout with hard minimum sizes; graphs are embedded in every box; trimming fights upstream code (R2, R11). |
| New terminal UI | Character grid caps refinement: no type scale, no pixel spacing, colors depend on the terminal theme; a terminal window cannot float in a corner (R1, R13). |
| Menu bar app | Not a corner panel; crowded category. |
| WidgetKit desktop widget | The system limits refresh rate; not real time. |
| Tauri / Electron | A monitor should not itself be a top resource consumer. |

## Visual direction

- Direction A "glass" is the product look: translucent panel, rounded system
  typeface, light and dark following the system (R14).
- Palettes: "sea" (blue performance cores, teal efficiency cores) is the default;
  "graphite" and "warm" are selectable.
- Direction C "line" (white, black bars) is kept to become a theme later.
- Direction B "instrument" (dark, amber segments) was not chosen; the owner said it
  looked like a music player.

## Layout rules the owner approved

1. Any size works (R2). The panel picks the richest layout that fits completely and
   never clips. Ladder, richest first: per-core columns with numbers → per-core
   columns → fewer processes → no processes → one-line strip → CPU percent and
   memory-pressure dot. Wide windows use two or three columns.
2. Thin windows are not reduced to a single number: a wide thin window shows a
   strip (cores, CPU, temperature, memory, network, top process); a tall thin
   window stacks the same items vertically. Text may shrink to about 76% before a
   layout gives up content.
3. Large windows add processes (3 → 5 → 7 → 9 → 12) and network sits directly
   under memory. CPU columns keep a minimum height before process rows are added.
4. Encoding: column height is a core's usage, the line across it is its frequency;
   wide columns are performance cores, slim ones efficiency cores. Memory bar: solid
   is app memory, lighter is compressed, the separate capsule on the right is swap.
5. One vertical split: a fixed-width side column on the right holds the swap
   capsule, the "swap" label, upload, and the process number columns; download and
   "compressed" start at the left edge.
6. Units are smaller and lighter than their numbers. Numbers use tabular figures.
7. Detail on hover: pointing at a core, memory segment, or process shows its exact
   values in a small chip; other cores dim.
8. Motion: columns move continuously; only the large numbers roll digit by digit;
   a layout change cross-fades briefly; dragging lifts the panel slightly. All of
   it is off under reduced motion.
9. The window can be moved, resized from any edge, and snaps to screen margins; it
   remembers size and position.

## Amendments after the owner used the first build (2026-10-06)

The owner dragged the first build through sizes and reported: content cut off in a
tall narrow window, numbers not under their columns, a hole under the network row and
under the process list in large windows, and a panel that had nowhere to live because
it was always on top. The owner asked for alignment at every size and proposed snapping
to set proportions instead of fully free sizes. These replace rules 1, 3, 8, and 9.

- The window snaps to its layout. While an edge is dragged the panel shows the layout
  that size would get; on release the window springs to exactly fit it. No size leaves
  empty space or clips, because the window is never a size the content was not made for.
- A layout may grow a limited amount where growing keeps it well proportioned: core
  columns taller and wider, the name column wider. Only the excess beyond that snaps.
- The layout for a dragged size is the one that covers most of it; among layouts that
  cover at least 90% as much, the one with more content wins.
- Columns: one column; or two (core columns | memory, network, processes); or three
  (core columns | memory, network | processes) only with five process rows, where the
  middle column is as tall as the list beside it. The core columns take the full
  height of the columns beside them.
- A layout's size depends only on the machine, the settings, and the scale. Positions
  come from the widest text a field can show, so nothing moves as numbers change.
- Pin: unpinned by default, so other windows can cover the panel; a pin button keeps it
  on top. Hide: a button sends it away; the number in the menu bar brings it back.
  Both buttons appear while the pointer is along the panel's top edge, and both are in
  the right-click menu.
- Menu bar: the total CPU percentage, always visible; click shows or hides the panel,
  right-click opens the menu. Can be turned off (`menuBar: false`).
- First launch shows core columns, memory, network, and the three busiest processes.
- Motion: columns ease to each reading; a layout change cross-fades; the snap overshoots
  slightly. Digits no longer roll (cost; see the blueprint amendments).
- The hover chip is its own small window, so the panel's edge cannot cut it off.
- Not done: full screen (a monitor filling the screen was judged not useful; the
  largest layout is twice the natural size), and a desktop widget (the system refreshes
  widgets on the order of minutes).

- Later the same day, agreed with the owner: a large window gets more content, not
  larger type. Type stops growing at 1.3 times its natural size (was 2). Beyond that
  the process list grows to 16 and 24 rows, and from 7 rows a second list appears
  beside it: the same processes ordered by memory. The two lists have the same columns;
  the figure a list is ordered by is the strong one, which is the only cue (no
  headers). They share every row line and end on the same row.

- With two lists the layout is three level columns: core columns with memory and
  network under them; processes by CPU; processes by memory. Both lists have the same
  number of rows.
- Logo (approved by the owner, 2026-10-06): a snowy owl with its eyes closed under a
  night sky, design `A2` on the board "标志 · 菜单栏" of the design canvas. Three colors:
  ink blue, warm white, a little amber. Drawn by `Sources/FtopUI/Logo.swift`. The owner
  rejected, in order: the core-columns mark, letter marks ("letters are unnecessary"),
  and bare geometric animals with staring eyes ("ugly, minimal to the point of creepy").
- Settings (owner, 2026-10-06: "this version must give the user a window to edit in"):
  first a standard settings window, since replaced by the control block described
  below, with every setting as a control; a change is written to the file and applied at once. The JSON5 file stays
  as the store and for people who prefer a file; macOS has no default app for `.json5`
  (nor for YAML), so the file is opened in TextEdit when nothing claims it.
- Menu bar: the text "CPU 19%" and nothing else. The owner rejected a bar glyph there
  ("I have no use for bars in the menu bar") and found a bare number odd.

## Amendment: GPU, power, and how a module is added (2026-10-07)

Partly replaced the same day by "badges instead of words" below; read that one for how the GPU and power look.

Approved by the owner on the boards "GPU 与功耗 · 各尺寸", "GPU 与功耗 · 菜单与设置", and
"加模块的规则" of the design canvas ("GPU 进面板", "功耗和 GPU 一起做", "用「VRAM」，频率一起显示").
A user had asked for a GPU monitor.

- GPU is a third group of columns after the core columns, in a color of its own, read
  the same way: height is usage, the line is frequency. It is one column because the
  system reports one figure for the whole GPU, not one per GPU core. In the detailed
  layout it has the same two numbers under it as a core.
- Power is the whole machine's, in watts. Parts of it (the GPU's share) are secondary
  and never replace the whole-machine figure.
- A figure is shown only where it cannot be taken for another part's. The first version
  put the watts beside the temperature in the title row, next to the CPU percentage, and
  put "Power 18.6 W" and "GPU 3.1 W" on one row; the owner found it unclear what each
  covered. So power is not in the title row or in any strip, and wherever it appears a
  scope name leads its row.
- Scope rows: every column layout that shows the memory detail has, under the network
  row, one row per scope. The row starts with the scope's name and every figure in it
  belongs to that scope, known by its unit: "GPU 37 % 3.1 W 56°" with "VRAM 1.4 GB" on
  the side column, and "Machine 18.6 W" with "AC 19.9 W" (adapter). These layouts are two
  caption rows taller than before; the owner accepted that for the clarity. Beside two
  process lists the rows take height from the core columns instead.
- By size: the smallest layout and the compact layout show neither. The plain strip
  adds the GPU column to the core columns. The rich strip shows the GPU as a small
  column in front of its percentage. The vertical strip adds a GPU row. The corner adds
  the GPU column. Column layouts add the GPU column and the scope rows.
- Where there are no scope rows, the GPU's power, temperature, and memory are in the
  hover chip of its column.
- "VRAM" is the label for the unified memory the GPU holds (owner's choice); the chip
  has no separate video memory.
- Both are on by default and can be turned off. No admin rights are needed for any of it.
- Menu: the right-click menu has one "Show" entry whose submenu lists the modules; the
  settings window lists the same ones. The menu bar still shows only CPU.

Rules for the next module, so the layouts keep adapting:

1. It uses only the six existing forms: a mark, a figure (one number known by its mark
   or its unit), a column group, a bar, a labeled row, a list (processes only).
2. It goes into one of four places: the column area, the stack (one row per scope: its name, then its figures, one more on
   the side column), the lists (no new list), the strip sequence.
3. It names its form at every size before it is built. One with no small form stays
   out of strips and the corner.
4. It takes room from the column area or the core columns' height before it makes any
   window larger; the one thing that may add height is a scope row. Its figures say
   whose they are: without a scope name beside it, a figure is shown only if it cannot
   be mistaken for another part's.
5. It is on or off, nothing else. Order is fixed: CPU, memory, network, GPU, power,
   later modules, processes.
6. Turning one off is recorded (`hidden` in the settings file), so a module added in a
   later version shows for everyone who has not turned it off.

## Amendment: capsule columns and continuous column motion (2026-10-07)

The owner chose form A on the board "核心图 · 动法与三种形式" and asked for motion that
reads as seamless on a 120 Hz display, with elegance first and its cost looked at afterwards.
This replaces "wide columns are performance cores, slim ones efficiency cores" in rule 4
and "columns ease to each reading" in the first amendment.

- Shape: every core column has the same width; the two kinds differ by color and by the
  gap between the groups. Track and fill are capsules (corner radius half the width, at
  most 8 pt at scale 1). The track is fainter than other tracks. The frequency line is
  1.5 pt, rounded, and stops short of the column's sides. An idle core keeps a 4 pt cap.
- Motion: a new reading moves the column's target at once and adds one animation that
  plays back the difference. Animations that overlap add up, so a column never stops to
  start again. Each one leaves and arrives with no speed and no acceleration, and about
  17% of it is still left when the next reading lands. Columns start 18 ms apart from
  left to right. The column ends on the reading itself; the value is not smoothed.
- Cost accepted by the owner for now: a column reaches a reading about 0.65 s late on
  average, and while readings change the render server is animating all the time.
  The 2026-10-06 measurements that led to the short ease still stand and were not
  repeated for this motion.
- Reduced motion and Low Power Mode: columns jump to the reading, as before.
- Not chosen: dots (no frequency) and a ribbon across the cores (implies transitions
  between neighbouring cores that do not exist).

## Amendment: badges instead of words, and the GPU out of the column area (2026-10-07)

Approved by the owner on the boards "B 方向 · 各尺寸与柱子重画" and "图标 · 系统图标对照"
("选 B 方向", "按你的建议来，开始实现"), after rejecting labels above or beside figures,
text scope rows ("谁会想看一堆文字"), and badges of different sizes in one row or block.
This replaces, in the GPU and power amendment above: the GPU as a third column group,
the scope rows written as text, the "By size" list, and rules 1, 2, and 4 for the next
module where they speak of a column group or a scope name.

- Every figure is led by a badge: a 20 pt circle with a 10 pt glyph. It is that size at
  every window size and in every row; only the type beside it changes. No figure has a
  word before it. Names are in the hover chip.
- One silhouette: every badge is the same soft disc, and every glyph's longer side is
  10.5 pt. A gauge adds an arc around the disc's edge, and the arc is the value:
  processor, GPU, memory (arc is the share used, color is the pressure). Temperature,
  watts, adapter, GPU memory, download, and upload have no arc.
- One type size in a row (owner, on the board: the processor's figure, text, and badge
  must not differ from the two beside it). The title row's processor, GPU, and chip
  temperature are all in the emphasis size, the same as the memory figure; the
  processor no longer has a larger number of its own. The owner confirmed it: the
  core columns already show the processor, so it needs no largest figure. In column layouts the temperature
  starts on the side column, so the title row is a pair like the rows below.
- Corner (owner, on the board): download, upload, and the whole machine's watts sit
  under processor, GPU, and temperature on the same three columns, so nothing is left
  empty on the right. This is the one place power appears outside the pairs; it is the
  machine's, with the laptop glyph. The vertical strip has its columns on top and the
  figures as one list under them.
- Whose the temperature is (owner, on the board: settle what it measures before
  aligning it). On the M4 Pro it comes from sensors across the whole chip, which the
  GPU shares, so it is not the processor's. Where the machine's pair is shown, that
  pair is watts and chip temperature, the same shape as the GPU's pair above it, with a
  plain badge; the title row is the processor alone, and what the adapter delivers is
  in the hover. Where there is no machine pair (power off, compact, corner, strips) the
  temperature keeps its place with a plain badge. On a chip that reports sensors on the
  processor's own clusters, the badge takes the processor's color and sits right after
  the processor's figure. That case is built but was not seen on real hardware.
- One temperature on the panel (owner: two temperatures a few degrees apart made no
  sense). The GPU's own temperature and its watts are in the GPU's hover; the GPU has
  one pair, usage and memory. This replaces "the GPU is two pairs" and the GPU-colored
  watts and temperature badges above.
- The network pair and the GPU and machine pairs are one grid: the same distance
  between all of its rows, and the block gap only above and below it.
- Color says whose a figure is: the GPU's three discs (memory, watts, temperature) are
  in the GPU's color, the machine's two are neutral.
- The column area is the cores and nothing else. The GPU is a ring: at the head of its
  own row where it has one, in the title row where it does not.
- Rows are pairs: one figure on the left edge, one on the side column, so the badges
  form two vertical lines that match the two ends of the memory and swap bars. Network
  is one pair. The GPU is two pairs (usage and memory; watts and temperature). The
  machine is one pair (whole machine and adapter; see the temperature rule below).
- Glyphs: system symbols for the arrows, the bolt, the plug, the laptop, and the GPU's
  stack; the chip, the memory module, and the thermometer are drawn in the app, because
  the system's close up at this size.
- By size: the smallest layout is three rings and no numbers. The plain strip is the
  mini columns, processor, memory, and the two rates. The rich strip adds temperature,
  the GPU, and the busiest process. The vertical strip is one figure a row. The corner
  and the compact layout carry the GPU ring in the title row. Column layouts with the
  memory detail have the pairs under the network row.
- Ring arcs follow readings the way the columns do (see the motion amendment below).
- Cost the owner accepted: the layouts are larger than before. The plain strip is about
  390 pt wide instead of 270, the vertical strip 86 instead of 60, the corner about
  255 by 125, and the standard panel three badge rows taller. A window smaller than a
  layout falls to the next smaller one, as before.
- Still text: the pressure word, and "Compressed" and "Swap" under the memory bar.
- The menu and the settings are one surface (board "菜单与设置 · 重新设计", built
  2026-10-07 on the owner's go-ahead, not yet seen by the owner on screen). A right-click
  on the panel or on the menu bar number brings up one block of round switches
  (`Sources/FtopUI/ControlPanel.swift`): the five optional modules; on top, menu bar,
  smooth motion, hide, quit; the three palettes; and "More", which opens in place the
  settings that have a value (interval, process rows, language, updates) and the settings
  file. A value is picked from a system menu. The right-click menu and the settings
  window are gone. A switch gives under the press; turning on, color spreads from its
  center and settles after passing full size once; turning off, it draws back without
  that. The ring around the chosen palette slides to the new one. With Reduce Motion
  on, only colors fade. A module that is on but that this machine gives no reading for
  is shown dimmed.

Rules for the next module, replacing 1, 2, and 4 above:

1. Its figures use a badge of the one size: a ring if the figure is a share of
   something, a disc if not. It brings a glyph that stays clear at 10 pt.
2. It goes into the stack as pairs, into the strip sequence as a figure, or into the
   title row as a ring. The column area is not available.
4. Its badges take the color of the part they belong to, or stay neutral for the whole
   machine. It takes height as whole pairs.

## The process list (2026-10-08, approved and built)

Approved by the owner on the board "进程列表 · 图标、悬停与点击" ("这样是好的", "就这样",
"走推荐路线就行了"). This replaces the two process lists side by side and the three-column
rows (name, processor, memory) in the layout rules above.

- A row is the app's icon in the same badge every figure has, the name, and the one
  figure the list is ranked by. The arc around the badge is the entry's share of what
  is in use right now. A process outside any app has a gear.
- Helper processes are folded into their app, under the app's name and icon, with
  their figures summed.
- The large window has one list. Two badges above it, processor and memory, choose
  what it is ranked by, the color of the arcs, and the figure. The extra width
  continues the ranking in a second column. Smaller layouts rank by processor and have
  no switch. The choice is kept as `processSort` in the settings file.
- The pointer on a row lights it and lets the others recede. No chip: the detail is in
  the card (owner: a chip over a process row or over the rates is not needed).
- A hover chip appears only where it says something the panel does not. Download and
  upload have none.
- A click brings up a floating card, a window of its own, so the panel keeps its size:
  icon, name, processor and memory behind the panel's own badges, and the heaviest
  folded processes. It has no buttons. It goes away on a second click, a click
  elsewhere, another app coming forward, Escape, a drag of the panel, or when its row
  leaves the list.
- Motion: a pressed row shrinks to 97% under a full highlight and springs back; the
  card grows out of its row on the same spring and leaves in a tenth of a second; a row
  whose rank changed slides to its place, an arriving row fades in; arcs follow readings
  like the columns. With motion off none of this moves.
- Rejected by the owner: a row that expands in place on a click, and a magnifier button.
- While a card is open nothing else speaks: no hover chip, and no other row lights up
  (owner: the chip appeared over the card).
- A list too short to fill both columns of the large window is split evenly between
  them instead of leaving one full column and a stub.
- Limits. The helper reports the 96 busiest processes and the 96 holding the most
  memory (32 until protocol 4; a helper granted before that needs `sudo ftop grant`
  again, and until then a large window's list can run short), so an app's sum covers its processes within those and can be a little low.
  The other figure in the hover and on the card comes from the other ranking when the
  app is in it. Ranks are not held steady when two entries are close; the board
  proposed that and it is not built.
- Measured on the M4 Pro without admin rights: of 2271 processes 4 had no readable
  path; 29 of the 30 holding the most memory sit inside an app bundle, helpers
  included. Faderly's `AppIcons.swift` was the model: ask the system for the app's
  icon, cache it, trim its transparent margin.


### A process's processor figure is a share of the whole machine (2026-10-08, owner's choice)

The owner saw the title row at `54 %` beside `Google Chrome 455 %` on a ten-core Mac.
Nothing was miscalculated: the title row was a share of the machine and the list was
percent of one core, with an app's helpers summed. The panel has no room to explain a
unit, so one symbol means one thing.

- A process's processor use is shown as a share of the whole machine, the unit of the
  title row: the per-core figure over the number of logical cores. Chrome in that
  picture reads about 46. No process figure is above 100, and the figures of a list
  add up to at most the title row.
- This differs from Activity Monitor on purpose; it counts one core as 100%.
- Small figures: one decimal below 10, whole from 10 (`0.4`, `9.9`, `10`, `100`), so a
  small busy process does not read `0`. The same rule in the rows, the card and its
  folded processes, the strip's busiest process and its hover, and `ftop probe`.
- `ftop probe --json` writes the same unit, unrounded (owner, the same day: "JSON 也换成
  整机比例"): `cpuPercent` of a process and of its folded processes is 0 to 100 of the
  whole machine (`ProcessList.asShareOfMachine`).
- Only what is shown and printed changed. Readings stay in percent of one core where
  they are measured and ranked; the ranking and "a list that rests" below are as
  before, and the arc is still the share of what is in use.
- The conversion is `Format.processShare` in `Sources/FtopCore/Format.swift`.
- Widths: the widest processor figure is now `100`, so in a row the widest figure is
  memory's `88.8`; the row keeps that room and the name gains the rest. Layout sizes
  did not change.
- Not chosen, do not offer again: keeping percent of one core in the list.

### A list that rests (2026-10-07, built, awaiting the owner's look)

The owner's report: readings of busy processes cross every second, so the list re-sorted
every second, and in the wide two-column list rows flew from one column to the other.
Each move was fine; all of them together looked hurried.

- The list is ranked by a level, not by the current reading. The level rises with the
  reading at once and falls slowly (about four seconds), so a process that becomes busy
  takes its place immediately and does not drop out after one quiet second.
- An entry passes another only when it is clearly ahead: by 12% plus one point for
  processor use, by 4% plus 24 MB for memory. Two rows shown out of order therefore
  differ by less than that. The figures on the rows stay the current readings.
- How a row moves depends on how far it goes. Trading places with its neighbor, it
  slides past it (a spring that settles in about a third of a second and does not pass
  its place). Going two rows or more, or to the other column, it would cross the rows
  between, so it turns over where it stands: what it showed rises 6 pt and fades in
  140 ms, then it comes in at its new place from 6 pt below in 220 ms. A row new to the
  list fades in (220 ms), one dropping out fades away (160 ms), neither travels.
- All moves of one sample start together, and all are over within 400 ms, so the list
  is still for most of every second. Figures change without animation. With the
  system's Reduce Motion on, every move is a fade in place.
- Considered and not built: a three-dimensional flip of each row (the owner's
  split-flap idea). It says "this slot changed", not "this row went there", and at a
  row height of 20 pt the perspective does not read; the turn in place above keeps its
  rhythm without the perspective.
- While the pointer is on a row the order is held, so a click lands on the row it was
  aimed at. Figures and arcs keep updating.

The rule is `SteadyRanking` in `Sources/FtopCore/ProcessRanking.swift`.

## Amendment: one group per kind of core (2026-10-08)

A user's M6 has three kinds of core (super, performance, efficiency; issue 8) and the
panel had two groups. The owner asked for any number ("可以写成 N 组 … 能自适应，这个很重要")
and accepted the color rule. This extends "the two kinds differ by color and by the gap
between the groups".

- A chip has as many groups as it has kinds of core, fastest first, with the same gap
  between each. Nothing names a chip or a count. Chips with two kinds are unchanged.
- Colors run in even steps from the palette's performance color to its efficiency
  color: three groups put the middle one halfway, four at thirds. No palette gained a
  hand-picked color.
- Seen by the owner only as reference images of three groups; four groups and the real
  panel on such a chip have not been seen.

## Full-screen spaces (2026-10-08, built, confirmed by the owner on the real panel)

The owner's report: the panel, unpinned and covered by other windows, appeared on top of
a full-screen video in Chrome. It had been allowed into every app's full-screen space
whether pinned or not, and in that space nothing else covers it.

- Unpinned, the panel is an ordinary window: other windows cover it, it does not enter
  another app's full-screen space, and it lives on one desktop. A click on the menu bar
  number brings it to the desktop in view.
- Why one desktop: a first build kept it on every desktop and only withdrew the
  full-screen permission; the owner still saw it over the video. A panel that follows
  every desktop follows into full-screen ones too.
- Pinned, it is on top everywhere, full-screen spaces included (owner: "置顶时出现"), so
  it can be watched beside a full-screen game or render. One click on the pin removes it.
- No new switch. The right-click block still opens over a full-screen app from the menu
  bar number.
- Not chosen: keeping the panel out of full screen even when pinned; in full screen the
  menu bar is tucked away too, so nothing of ftop would be in view.

## The menu bar item: one reading, a glyph and its number (2026-10-08, approved and built)

Approved by the owner on the boards "菜单栏显示哪一项" ("我可以选 A") and "菜单栏 · 图标与数字"
("画法一挺好的"), with two corrections: no Chinese in the menu bar, and the network as one
direction only so the item stays short. This replaces "Menu bar: the text "CPU 19%" and
nothing else" and "The menu bar still shows only CPU" above.

- The menu bar shows one reading, chosen by the user: processor, memory, GPU, download,
  upload, or whole-machine power. Processes are not offered. The default is the
  processor. It is `menuBarShows` in the settings file.
- The choice is one row under "More" in the control block, picked from a system menu.
  The closed block is unchanged. The row is dimmed and inert while the menu bar item is
  off. Not chosen: a row of five discs in the block (the same glyphs twice, one row for
  the panel and one for the menu bar, with nothing to tell them apart).
- The item is the reading's glyph and its number, no word: the glyph is the name, so
  there is no language in it. The glyphs are the panel's, in one color that follows the
  menu bar. The unit is smaller and lighter than the number, as in the panel.
- Not chosen: the number inside the glyph (7 pt digits, and "100" does not fit), a
  translucent number over the glyph, the panel's ring badge (its glyph is 8 pt there),
  a ring with no number.
- Alignment (owner: "this is very important"). The item is drawn as one picture,
  `Sources/FtopUI/MenuBarPicture.swift`, not laid out by the button. The glyph's middle
  and the middle of the digits' height are the same line. The figure starts a fixed
  distance after the glyph's ink, not after its box, so a narrow arrow and the wide chip
  are spaced alike. The glyph sits on whole pixels.
- Width (owner, on the first build: "a large empty area on the right; what about two
  digits?"). The first build kept room for the widest figure, "100%", so every two-digit
  figure left a hole. Now the item is as wide as its figure. It grows at once when a
  wider figure comes and narrows only after no figure that wide has come for a minute,
  so the items beside it move rarely. Inside that room the glyph and the number are one
  group in the middle, so what a shorter figure leaves is the same on both sides and at
  most half a digit a side in the usual case. Rates and watts have one decimal below
  100 and none above, so no figure has more than four characters.
- The reading does not have to be one the panel shows. A reading the machine does not
  give is a dash.

## Amendment: the GPU has a column of its own (2026-10-09, direction approved, real panel not yet seen)

The owner's picture of 0.2.4: in the compact layout the GPU's percentage and the
temperature stood above core columns that were not theirs, at places that matched no
column on any machine or at any width. Tried and rejected by the owner on the page
"ftop · 标题行对齐 · 对比": moving the two to the right edge, and starting them on the
left edge of some core column (a line met, and still no column they belonged to).
Approved on the page "ftop · GPU 柱子 · 设计稿": form A, the wide column ("方案 A 是比较合理的").
A user had asked for the same in issue 8. This replaces "The column area is the cores
and nothing else. The GPU is a ring" and the GPU's pair of usage and memory above.

- The rule: a figure above the columns stands over columns of its own, and those are as
  wide as it is. The processor's figure is over the core columns; the GPU's is over the
  GPU's column. Nothing else is above the columns.
- One column, because the system reports one figure for the whole GPU. It is not drawn
  as several to make room for text (owner). Instead it is as wide as its figure's room
  for the widest value (`100 %`), so the badge starts where the column starts and the
  figure ends where the column ends, by construction, on any machine and at any size.
- It reads like a core column: height is usage, the line is frequency. It is in the
  GPU's color, set apart by a gap wider than the one between kinds of core. This gives
  the GPU's frequency a place on the panel (it was open below).
- Where the core columns have rows under them in the same column, the GPU's column is
  as wide as the side column, so the GPU's badge and column, the swap capsule, upload,
  and the figures on the side column share one line.
- The chip's temperature has no columns and leaves the title row: it is in the
  machine's pair where that is shown; in the compact layout on the memory row's side
  column, over the swap capsule; with power off in the larger layouts, in the second
  place of the GPU's pair. A temperature that is the processor's own stays beside the
  processor's figure.
- The GPU's pair is what it holds and what it draws (memory, watts), since its usage is
  now its column. Chosen without the owner's word on it; to be confirmed.
- In the detailed layout the GPU's column has its frequency under it and no second
  usage number.
- By size (owner, after dragging the first build: every size needs its own form, and
  each must line up; drawn on the same page, built the same day, not yet seen on the
  real panel):
  - Smallest: unchanged, three rings. It has no columns.
  - Plain strip: unchanged, no GPU; it is the first figure to go.
  - Rich strip: the GPU reads as the processor does, its column and then its figure.
    The column is a mini column three times as wide, level with the mini cores. The
    order is processor, GPU, temperature: the two with columns first.
  - Vertical strip: the GPU's mini column at the right end of the column area, as
    tall as the cores; the list under it is processor, GPU, temperature, and on.
  - Corner: the large panel's two lines in small. The GPU's block is as wide as a
    figure and carries the GPU, its column, the swap capsule, upload, and the
    temperature; the left edge carries the processor, the cores, the memory bar,
    download, and the machine's watts. This replaces the corner's three columns
    (processor, GPU, temperature over download, upload, watts), whose middle column
    matched no core column. One row taller.
  - Compact, full, detailed: the wide column described above.
- With the GPU off, every layout is as before, the title row included.
- Cost: sizes changed. The compact layout's second column is wider (the memory row now
  holds the temperature); the detailed layout is wider by the GPU's column.

## Resize cursors and up to three menu bar readings (2026-10-21, approved and built)

Built by a contributor (pull request 26) and approved by the owner after a review of the
rendered changes: up to three readings is fine as long as the default stays one ("最多显示
三个是 OK 的，但默认情况下显示一个"), which it is; the "Resize" switch stays beside the
palettes with that name. It extends "The menu bar item: one reading" above and rule 9
(resized from any edge).

- Resize cursors. Within 9 pt of an edge inside the panel, in a 20 pt square at a
  corner (at most a quarter and a third of a small panel's shorter side), or in a 6 pt
  ring around the outside of the panel, the pointer shows the system's frame resize cursor for that edge or corner
  (`NSCursor.frameResize`), and a press there resizes the panel the way its border
  does: the layout follows the drag and the window snaps on release, keeping the edges
  that were not dragged. The pin and hide buttons, hover chips, and lit rows stay quiet
  there, and none shows over the pin and hide buttons.
- With the switch on, the panel does not use the system's border resize at all: the
  system's resize area reaches a little inside the panel and took presses in the band
  first, and while the system resizes the window the cursor it reports is the arrow
  from the start of the drag to its end (logged on the owner's Mac; ftop could not
  replace it, with or without the permission below). Every edge drag goes through the
  band instead. The band is wider than the system's area because nothing is outside
  the border any more; at 5 pt the pointer often crossed it between two mouse events.
  With the switch off the window resizes from its border as before.
- The ring is a clear child window under the panel (`Sources/FtopUI/ResizeHalo.swift`),
  added after testing found the band alone hard to hit, the corners most: the band had
  no outside part, and the panel's rounded corners let the pointer through at their
  tips. The ring takes those tips too. Like the system's border it takes presses just
  outside the panel. It is kept exactly around the panel, also where that reaches under
  the menu bar.
- ftop is never the active app, and macOS ignores a background app's cursor; the first
  build set the cursor and nothing showed. While the switch is on, the app sets the
  window server's connection property "SetsCursorInBackground" (private, declared in
  `Sources/CFtopSys`), which lets the cursor through. Turning the switch off clears it.
- The cursor holds through the whole drag and returns to the arrow on release. While
  the drag lasts, clear windows of ftop's cover every screen, so a pointer that runs
  ahead of the panel's edge is never over another app's window, whose cursor (a text
  field's I-beam) would replace the resize cursor. They are made at launch and when the
  screens change, and only shown during a drag: made at the press, a fast first move got
  out before they were up. Measured on two 5K displays: about 2.4 MB for both, 27 ms to
  make, 12 ms to show. A 512 pt window following the pointer instead was outrun by fast
  drags while the panel re-laid itself out.
- It is a switch, "Resize" ("调整大小"), on by default, in the free place of the palette
  row of the control block, left of "More". It is `resizeEdges` in the settings file.
- Menu bar. `menuBarShows` is a list of one to three readings, in the fixed order CPU,
  memory, GPU, download, upload, power; a file that names one reading as a string still
  reads. The "Menu bar shows" row lists the chosen names; its menu checks each pick on
  or off, cannot remove the last one, and dims the rest once three are chosen.
- The item draws each reading as before (glyph, figure, unit, its own steady room) with
  8 pt between readings, as one picture.
- The "Menu bar shows" row names one reading by its name and several by their glyphs,
  the menu bar's own, in its order (owner's choice). Three names did not fit in English:
  the row's value has 132 pt beside the title, and 17 of the 20 combinations of three
  were cut in the middle. The glyphs are spaced by their ink and their middle is the
  middle of the value's digits, as in the menu bar; the last one ends where a single
  name ends, the same distance before the arrow.
- Still open: whether the menu should stay open while several readings are picked (a
  system menu closes after each pick).

## The whole machine's glyph is the kind of Mac (2026-10-31, approved and built)

Built by a contributor (pull request 28) and approved by the owner on 2026-10-31 in pull
request 28, after a review of the rendered kinds in light and dark, in the full panel
and both corners. The owner took the contributor's recommendation on all four open
points: the shared laptop, the system's symbols, the firmware name with the laptop
fallback, and `productName` in `ftop probe --json`. This replaces "the laptop" in the
badges amendment's glyph list and "with the laptop glyph" in its corner rule.

- The whole machine's watts are led by the kind of Mac it is, in the system's own
  symbols: a laptop for every MacBook, `macmini`, `macstudio`, `desktopcomputer` for
  the iMac, and `macpro.gen3`. A Mac whose kind is not known keeps the laptop.
- The kind comes from the start of the name the firmware gives the Mac
  (`IODeviceTree:/product`, `product-name`, such as "Mac Studio (M5 Max)"), read once
  at launch. No table of model numbers: from the M2 on they are "MacNN,N" for every kind.
- MacBook Air and MacBook Pro share the laptop. The system has no symbol for either,
  and at 10.5 pt the only detail its laptops differ in (the notch) is under a pixel and
  is on both. The name is in the power hover instead, before the watts.
- Not chosen (contributor's recommendation): drawing Mac mini and Mac Studio in the
  app. Both system symbols read as flat boxes and look alike side by side, but the
  panel shows one machine at a time and neither reads as a laptop.
- The badge and the figure are placed the same for every kind, so the layout does not
  depend on it. The menu bar's power reading keeps the bolt.

## GPU usage is busy time weighted by clock (2026-10-31)

- Approved by the owner on 2026-10-31 in pull request 30. The contributor who proposed
  it found the GPU figure high at rest on their Mac and measured it. Evidence in
  `docs/evidence/2026-10-28-gpu-usage/`.
- The GPU's usage is the share of its peak throughput in use: for each performance
  state, the time in it times its clock, summed, over the interval times the top clock
  (`Σ residency_i × f_i ÷ (total × f_max)`). The data is IOReport `GPUPH` and the
  `sgx` node's `perf-states`, the same data the frequency line uses. It equals busy
  share × frequency ÷ top frequency.
- Why: the figure should answer "how much of the GPU is being used", not "what share
  of the time was it awake". Watts already answer the power question in the GPU's
  pair. Voltage was considered (V²·f) and rejected: it restates the watts, needs a
  voltage table the chip lists four variants of, and breaks the geometry below. Windows
  has used the clock-weighted definition for the CPU since Windows 8.
- Geometry: the column's height is this usage and its line is frequency ÷ top
  frequency, so the column never rises above the line, and the column touching the
  line means 100 % busy at that clock. A column touching a line held mid-way reads
  "saturated, clock held down" (thermal or power limit); a low line with a low column
  reads "slow compositing". The limit signal lives in the shape, with no new element.
- Fallbacks, in order, each named in `ftop doctor` as the temperature's sensor level
  is: clock-weighted (`GPUPH` with a known clock) → busy share from `GPUPH` when the
  clock is unknown (a state past the table, as on the M6, or no table) → the driver's
  `Device Utilization %` when IOReport gives nothing. A value none of them can give is
  unavailable, never 0. Busy share 0 with the table known is a true 0. During the game
  recording the driver's `Device Utilization %` read 0 six times while the hardware was
  32–62 % busy; `GPUPH` never did.
- A state past the table (the M6 lists P14 and P15 against 13 values): an interval that
  ran in one has no clock, so it shows the busy share, which is never below the
  clock-weighted figure, and the next interval goes back. The figure can step up for
  that one sample. `GPUUsageTests` pins this.
- Nothing on the panel changes but the figure; the menu bar reading follows it. The
  hover does not show the busy share: on an M4 Pro at rest the `GPUPH` non-idle share
  read 43–68 % while the driver's `Device Utilization %` averaged 12.7 %, so it is not
  the number Activity Monitor shows on every chip, and beside a low figure it reads as
  alarming. `ftop probe` and `probe --json` print it.
- The word stays "usage". Activity Monitor and `nvidia-smi` show busy time, so the
  numbers differ from theirs.
- Known gaps, accepted, measured on the contributor's M5 Max (full load 84 W):
  - Lowest clock at rest: the window server compositing a 5K display at 338 MHz reads
    7–10 % (busy 34–44 %) at about 0.8 W, 1 % of full-load power; about 8× the power
    share. The clock-weighted figure counts cycles; the lowest clock is also the lowest
    voltage, so each cycle costs less energy than the definition assumes.
  - Graphics load at mid clock: a 4K, 120 fps game in an Android emulator reads 42 %
    (busy 59 %, 1.17 GHz average, driver 50 %) at 10 W, 12 % of full-load power; about
    3.5×. The clock bounced each frame between the top step and the lowest three.
  - Why not V²·f: in these measurements V²·f stays at a fixed 2.7–2.9× of the power
    share at every clock, so it is the better power proxy. It was still not chosen: it
    restates the watts beside the figure, needs a voltage table the chip lists four
    variants of (about 5 % error), and breaks the column-under-line geometry unless the
    line also changes, which would pin the 338 MHz line at 7.5 % height and hide a clock
    held mid-way. The constant 2.8× that remains under either definition is the share of
    cores busy, which no readable counter reports (`ut-aggd.md`). Evidence:
    `game-4k120.md`.
- Not done: the CPU core columns keep their time-share definition; the GPU column is
  the one column with the clock-weighted one, and the README says so.

## Open at login (2026-11-05, approved and built)

Approved by the owner in issue 32 on 2026-11-04 as an opt-in switch. A contributor's
branch (lanstar128/ftop, `feat/process-control-login-storage`) was read as a reference
only. Its settings window and storage reading are declined (see "no disk panels").

- One row under "More", "Open at login" ("登录时打开"), between "Updates" and "Open
  settings file". This is the name macOS uses in Login Items. The closed block is unchanged.
- It is the system's registration of the app itself (`SMAppService.mainApp`), with no
  helper and no launch agent file. The state is read from the system each time the
  block is shown or refreshed, never written to the settings file, so turning it off in
  System Settings shows here too.
- Off by default. Only a click on the row registers or unregisters the app: nothing does
  it at launch, on update, or from the settings file.
- The row's value is what the system reports after the call, not that the call
  returned: "Off", "On", "Needs approval ↗", "Unavailable" for a status ftop does not
  know. A click with "Needs approval" opens Login Items. So does a registration that
  comes back needing approval, and then the block is put away.
- Offered only to a copy in /Applications or ~/Applications (subfolders count, links
  are followed). Anywhere else (Downloads, a disk image, a translocated copy, a build
  folder) the title is dimmed, the row does nothing, and the value says "Move to
  Applications first" ("需先移到“应用程序”"), left readable because it is the one thing the
  row says then. This fits the row's 150 pt beside the title in English.
- A click with the row on or off goes straight through, with no menu: the value has no
  "›" because there is nothing to pick.
- Checked on an ad-hoc signed copy in ~/Applications (2026-11-05): off → on → off, each
  matching the system's own login item record (`sfltool dumpbtm`: enabled, then
  disabled). The same copy outside Applications read "not installed" and a click did
  nothing. Not checked on the real system: the approval path, which needs Login Items
  turned off by hand in System Settings, and a Developer ID copy.

## End and Force End on a process row (2026-11-04, approved; built 2026-11-05)

Approved by the owner in the reply on issue 32 (Nongfsq/ftop, 2026-11-04). A contributor's
branch was the reference; outside pull requests are not taken, so this is ftop's own code.
The rest of that branch (a settings window, a storage reading) was declined.

- A right-click or Control-click on a process row opens the control block with the
  process on top: its name and `PID n`, then End and Force End as text rows (Force End
  in the critical color), then the switches as before. Opened from the background or the
  menu bar, the block has no process. A left click still opens the card, which keeps no
  buttons.
- An app's row acts on the app's main process, found when the block opens among the
  running apps by where its process runs from, not on the helper that was busiest. End
  asks the app to quit (`NSRunningApplication.terminate`), so it can ask to save or
  decline; Force End is `forceTerminate`. A process outside any app gets SIGTERM or
  SIGKILL. A row of several processes inside a bundle that no running app owns has no
  one process to ask, so it offers nothing.
- Each action asks first: name, PID, and what will happen; Cancel is the default button,
  and Return and Escape cancel.
- The start time (`proc_pid_rusage`, `ri_proc_start_abstime`) is recorded when a process
  is first sampled, beside its app path. It is checked when the block opens and again
  after the confirmation, so a process id reused by another program is never signalled.
  Never signalled either: PID 1 and below (the kernel, launchd, and a process group),
  ftop itself, and another user's process (real or effective user not the user's).
- Refused: End and Force End are dimmed and End's row says why in a few words (ftop
  itself, System process, Another user's, Has exited, No longer this process, No main
  process). A refusal after confirmation is said in an alert.
- No admin rights: `ftop-helper` stays read-only and unchanged, and with a granted helper
  the list shows other users' processes that ftop still will not end.
- The rules are `ProcessControlPolicy` in `Sources/FtopCore/ProcessControl.swift`; the
  system calls are `ProcessControl` in `Sources/FtopSensors/ProcessControl.swift`; the
  confirmation is `Sources/FtopApp/ProcessEnding.swift`.
- Limits, accepted: between the last check and the signal there is a window of
  microseconds in which the id could be reused; macOS has no process handle to close it.
  The start time is cached per process id and name, so a program that exits and comes
  back under the same id and name within one sample reads as "No longer this process"
  until its id leaves the list. Those refuse; they never signal the wrong process.

## Swap as a menu bar reading (2026-11-11, approved; built)

Suggested in issue 39 by someone who reads the menu bar to tell whether the Mac is short
on memory. The owner picked the glyph from six drawn on one board, in the menu bar at
its pixels on light and dark bars ("用 A"). It extends "Resize cursors and up to three
menu bar readings" above.

- `menuBarShows` can name "swap": the swap in use, in binary gigabytes with one decimal,
  as the panel's hover writes it ("1.3G"; none in use is "0.0G", a reading, not the
  dash). It is read with memory and sits after it in the fixed order: CPU, memory,
  swap, GPU, download, upload, power. It counts toward the three. The panel is unchanged.
- The glyph is the exchange sign, drawn like the chip and the module: an arrow to the
  right over an arrow to the left, each with one barb, 11 units wide. Left and right,
  so it does not read as the network's up and down.
- Not chosen: the module with an arrow out of it (a sign or a tag at 12 pt); a drive
  cylinder (reads as disk use, which ftop does not show); two stacked modules (reads as
  copy or windows); the system's `arrow.left.arrow.right` (thinner than the drawn
  glyphs beside it); a small capsule like the panel's (reads as a switch).

## The menu bar item can be only an icon (2026-12-29, approved and built)

Asked for in issue 41; the owner approved building it. It replaces "cannot remove the
last one" and "one to three readings" in "Resize cursors and up to three menu bar
readings".

- `menuBarShows` can be empty. The item is then ftop's owl in one color, following the
  menu bar, with no number. Click and right-click do what they do on a reading.
- The "Menu bar shows" menu starts with "Icon only", which clears the readings;
  unchecking the last reading does the same. The row reads "Icon only".
- With only the icon and the panel hidden, ftop takes no readings at all.
- The mark is the app icon's owl drawn for one color: head and shoulders, with the facial
  disc cut out and the closed eyes and the beak in it. The owner saw the drawing and asked for
  the release on 2026-12-29.

## Rejected by the owner (do not reintroduce)

- A processor figure larger than the figures beside it (2026-10-08): the core columns
  already carry it.
- Divider lines between modules.
- Thin strips: bars under the network numbers, hairlines under process names.
- A network row that mirrors the memory capsule (it read as "capsule = download,
  capsule = upload").
- Spreading download and upload to opposite edges with bold enlarged numbers.

## Open

- Whether the frequency line across each core column stays; the owner was asked and
  answered "leave it as is", so it stays for now.
- The GPU's frequency: closed on 2026-10-09 where the GPU has its column (the line
  across it). Still only in the hover in the corner and the strips.
- Further optional modules (process icons, finer memory breakdown, battery). GPU and
  power are decided above.
- A module that is off and that this machine could not read is not dimmed in the
  control block: nothing is sampled for a module that is off, so it is not known.

## Evidence and limits

- The interactive trial in design/trial/ was checked in a browser at standard,
  full-stage, wide-strip, and tall-strip sizes. It is an HTML mockup with sample
  data; it proves the layout rules, not native rendering or real sensor readings.
- The canvas boards in design/canvas/ were never rendered by the author; only the
  owner viewed them. Their wide, corner, and strip panels predate rule 5.
