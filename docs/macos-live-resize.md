# macOS interactive window resize

AppKit's real live-resize lifecycle, rather than changes in width or height,
gates decorative render work. During the drag:

- The Metal artwork background keeps the last presented drawable. Its layer
  follows the window bounds, but allocation and the display link wait until
  the drag ends. The final size retains the existing resolution/power cap.
- Lyrics keep their playback cursor and geometry. Automatic scroll animations,
  per-row blur/glow, and the karaoke overlay yield during the drag and resume
  afterward; manual lyric seeking still works.
- Playback progress display ticks suspend until the drag ends. The player,
  audio engine, audio effects, and timeline clock are not paused or changed.
- The browsing viewport snapshot no longer publishes a redundant root state
  change for every point of geometry. Compact layout still changes when the
  responsive threshold is crossed.

## Acceptance checks

In a signed macOS app, play a track and repeatedly drag the window edges in
both browsing and immersive player modes. Try a narrow window, a wide
window, and dragging slowly with a pause before releasing. Confirm the
artwork and controls still fit, audio remains continuous, the lyrics follow
the live playback position after release, and the background animation and
progress bar resume normally. With an effect active, repeat with the audio
panel open and verify it remains inside the window. Check the app's render
diagnostics or use Instruments to compare frame times before and after on
the same Mac. The unit tests cover the lifecycle state and drawable allocation
policy; they are not a measured FPS benchmark.
