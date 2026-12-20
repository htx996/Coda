# Sound effects (macOS-first)

The playback settings now include 20 graphic-EQ presets and four independent
short convolution effects, plus Original and Custom. The 10 bands are
31/62/125/250/500/1k/2k/4k/8k/16k Hz, ±12 dB. Settings are device-local and
persist in UserDefaults; dragging a band selects Custom. Original is a true
steady-state bypass. EQ changes smooth over 80 ms; convolution transitions
crossfade over 25 ms. An automatic preamp estimates peak frequency boost and
an active-effects-only output bound protects against overshoot.

## Now Playing (macOS)

Open the immersive player's ellipsis menu and select **Sound Effects (音效)**.
The native SwiftUI in-window panel has Sound Effects and Equalizer tabs. An
active preset's name appears to the left of the favorite star as a text-only
button opening the same panel; choosing Original removes it without leaving an
empty spacer. Both the ellipsis menu and sound effects panel now use the
player's local viewport bounds and button anchor, not screen-level popover
placement. They are constrained to the window with scrollable contents when
space is limited. Click outside or use Escape to dismiss. The original
Settings page and panel use the same persistent selection and controls. The names of `eq.bass-full` and `eq.deep-low` are now
超重重低音 and 极重低音, respectively; their stable IDs and curves are unchanged.

## Integration

Each AudioPlayerRenderProcessor applies DSP to the newly copied Float32 PCM
before AudioStreaming's rate node and AutoMix hand-over EQ. Both decks read the
same non-blocking parameter store but own independent filter histories. The
existing volume, playback timing, buffering, muted seek and AutoMix envelopes
remain in place. On seek/rebuffer/mute or a new entry, filter history is reset.
Unsupported formats bypass. The sound-effects stage itself is independent of
streaming source and account; no network behavior is changed.

## Preset provenance

The 20 EQ parameter arrays, names and RBJ filter math are adapted from the user's
Kumone 24FX configuration (numeric curve reference: AllenHeartcore/audioeffect-ncm,
commit 0df0eacb, GPL-3.0). The four convolution categories use **new synthesized
FIR responses**, not previous or extracted WAV assets. Their sound is not
claimed to be an exact match for the earlier Kumone responses. They use sparse
stereo reflections and normalized windowed-sinc tonal filters. Original audio
assets and third-party binary effects are not included.

## Verification

`swift test --filter SoundEffectTests` covers the catalog, exact original bypass,
finite/distinct processing for each of the 24 presets, mono and high sample rates,
dual-deck shared settings, reset behavior and persistence. Listening and actual
output-route/AutoMix validation on hardware remain necessary before release.
`NowPlayingPanelPlacementTests` covers above/below fit, constrained height/width
and edge clamping for both panels across compact and regular viewports. Actual
interactive visual verification remains necessary.
