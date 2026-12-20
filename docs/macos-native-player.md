# macOS AppKit playback surfaces

The wide and compact immersive layouts now lives in a retained flipped AppKit view.
The existing split geometry still supplies the cover, control, footer and
right content dimensions. These are set directly without requesting intrinsic
fitting sizes from the full SwiftUI player. The cover is a CALayer with cached
image content, a rounded clip and an explicit shadow path. The original Metal
artwork flow remains a single native surface with live-resize gating. It is
hosted as a separate full-window sibling behind the foreground rather than
inside the clipped, safe-area-sized native controls view. This lets the
transparent macOS titlebar display the artwork flow behind the standard
window buttons instead of revealing the browsing toolbar, while preserving
the previous foreground layout and handle clearance.

Metadata (including the active sound effect and More button), quality /
scrubbing controls, transport, volume, device routing, playlist/queue/comments
and the footers keep their existing SwiftUI implementation inside small,
independently sized hosting views. No audio engine, EQ, account, panel
selection, or navigation state is duplicated. The More button and the optional text-only effect shortcut each anchor a native
SwiftUI popover to the clicked button in their retained metadata island.
They share the active panel selection and the sound-effect settings content;
repeated clicks on the same anchor toggle its presentation, and stale
dismissals cannot close the other anchor. The system chooses its placement on
the display (a native popover can extend beyond the window). The popover,
output picker and other player popovers use semantic foregrounds and the
unaltered system material, without a custom backing, border or forced
presentation appearance. The sound-effect form lets the popover material
show through its scrolling area. The compact player uses the same retained native surface and preserves its
existing artwork/header/controls/content arrangement. A 12-point hysteresis
around the original 1180-point breakpoint avoids repeated layout mode changes.

The macOS lyric column uses a native NSScrollView, reusable visible rows,
Core Text layout caches, the existing timed-glyph renderer for active lines,
and playback cursor observation. Following uses a native display link and
critically damped clip-view scrolling, without driving the SwiftUI view graph. During resize the text layout width is
bucketed at 16 points and the font size is held, avoiding repeated shaping
of every line; on release the exact width and responsive font are restored. Lyrics support
translation, romanization, furigana, background vocals, overlap, clicking to
seek, manual scrolling and automatic return. Row opacity and blur are
decorative; the blur is switched off while dragging. iOS is unchanged.

The main NSWindow records live-resize display-link cadence (all pages, one link) in the existing
FrameMeter diagnostics under 窗口缩放. This is a diagnostic, not a benchmark
result. Compare actual Mac frame times with the previous version using the
same song, artwork, window size range and display. Verify cover click,
favorite/playlist, more-menu/EQ, volume, transport, device, queue,
comments, annotation controls, timed and untimed lyrics, manual scroll and
seeking, narrow-player transitions, minimized/hidden window recovery, and
playing continuously during a drag. The current build/test environment may
not expose a Metal device or interactive WindowServer.


## Main window edge/corner resize

The browsing shell retains each offscreen tab's last viewport and compact/wide
mode. Only the shown page follows the real window bounds continuously.
During a drag, its expensive inherited content-width value changes in 24pt
steps (the song list's 700pt breakpoint remains exact); when mouse-up ends
the native live-resize lifecycle, the actual width is restored. Window bounds,
visible page frame and chrome positions are not quantized. Native glass uses
a lightweight, theme-colored surface without live refraction during dragging;
the original Liquid Glass returns at release, while controls remain mounted.
Animated mix art also yields while the window resizes. Audio, navigation
history, scroll positions, sound effects and EQ are not changed.
These are code-level reductions in resize workload. Verify on the actual Mac
with a Release build and measure frame cadence in the performance log; compare
the same window size range and content before/after. The display link measures
main-thread callback cadence, not compositor presentation FPS.

## Responsive home shelves

The aggregate home page measures its actual viewport once, outside the
vertical scroller (24pt steps while dragging, exact width after release).
The width travels as an explicit value through the retained section hosts
and participates in their equality checks. A stale inherited navigation
width therefore cannot leave a finite shelf at its original width. Native
layout regression tests resize an offscreen NSWindow and check both the
horizontal scroll viewport and its actual document width. Finite
featured card, cover, artist, and recommendation-song shelves grow to use the
available width, up to a reasonable per-card size limit; shelves that have
more items than fit keep their original horizontal scrolling behavior.
Listening modes choose up to four rows. Wider windows can fit more columns,
so the 48-mode shelf uses three rows when enough columns fit and fits the
remaining space with proportionate square cards. The outer scale/frame of the
existing featured and mode bitmap faces changes without rebuilding their blur
or shadow geometry. Very small result sets intentionally keep a maximum size
rather than stretching one or two cards across a large screen. iOS and iPadOS
retain the original shelf layout.
