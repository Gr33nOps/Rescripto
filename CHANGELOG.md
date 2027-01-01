# Changelog

All notable changes to Rescripto are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.4.0] - 2027-01-01

### Changed

- Every screen has been redesigned. It is still black and white, with larger
  text, no boxes around everything, and one clear main button per screen.
- Your draft now fills the Rewrite screen. Tones, the microphone and the
  Rewrite button sit at the bottom, where your thumb is, and the page scrolls
  to the result when it is ready.
- All tones can be opened as a list with a description of each.
- In Pro mode, the options are in one panel and the Rewrite screen shows what
  they are set to.
- History shows the rewritten text first.
- The app icon is a white mark on black with proper space around it, and it
  follows your wallpaper colours on phones with themed icons.
- The app starts with less work: History, Models and Settings are only built
  when you first open them.
- Short English messages are rewritten on the device much faster. When the
  model hands an English draft back unchanged, the second try is faster too.

### Fixed

- Danish and Dutch messages that share words with English are no longer
  treated as English.
- The "Add a cloud provider" notice goes away as soon as you add one, and the
  keyboard stays open when it does.
- Every screen fits at double text size on a small phone.
- The keyboard no longer comes back over the result when you close the tone
  list or the options after a rewrite.
- The strip behind Android's gesture bar matches the app when its theme differs
  from the phone's.

## [1.3.4] - 2026-12-28

### Fixed

- On-device rewrites work again after you leave Rescripto and come back.
  Closing a window, by pressing Back or after using the text selection menu,
  made every later on-device rewrite end with "The model didn't return any
  text" until the app was force-stopped.
- Closing a Rescripto window no longer unloads the model that another open
  Rescripto window is using.

## [1.3.3] - 2026-12-28

### Fixed

- Good rewrites are no longer thrown away because they write 3pm as 3:00 PM,
  spell out a number, add a thousands separator or say "unable to join"
  instead of "can't make". If a number, time or detail may have changed, the
  result now says so and is shown anyway. Unrequested translations are still
  rejected.
- A translation asked for in a custom instruction or tone is kept.
- A model download interrupted during its final check now finishes the next
  time you tap Download, instead of failing every time.
- Casual English is no longer mistaken for Dutch or Afrikaans, which made
  Rescripto throw away good rewrites.
- The Quick Settings tile works again on Android 10 and newer. It opens
  Rescripto with the text you copied, and has a proper icon.
- Using Rescripto from another app's text selection menu no longer stops
  later rewrites from being saved to History.
- Applying the server's copy in WebDAV sync now restores rewrite history too,
  without duplicating entries already on the phone.
- The clock and battery icons in the status bar are visible in the light theme.

## [1.3.2] - 2026-10-27

### Changed

- Rewrite instructions now explicitly preserve the draft's language and time
  format, including mixed-language passages. A clear translation or number
  change is rejected before it reaches history. On-device rewrites can retry
  a rejected draft by language passage; the original text remains available
  if the model still cannot preserve it. Small models can still make mistakes;
  review the result before using it.
- Added a hint beside the intensity controls explaining that Full rewrite can
  produce stronger tone changes, especially with small models. Simple mode also
  explains where to find this setting.
- Clarified the store description that preservation is an instruction to the
  model, not a guarantee, and that results should be checked before use.
- Clarified that on-device rewrites can take minutes on some phones and that
  model speed varies by device.
- Added an on-screen reminder to compare AI results with the original before
  sending. A missed-meeting safeguard also rejects an English rewrite that
  silently drops the speaker's inability to attend.
- Silence-only local dictation no longer adds a `[ Silence ]` marker to the
  draft.

## [1.3.1] - 2026-09-16

### Changed

- The APK is now built exactly the way F-Droid builds it, so F-Droid can
  check that its copy matches this one byte for byte. The app itself works
  the same as 1.3.0.
- The release APK is now `app-arm64-v8a-release.apk` and its version code is
  202 (the app's build number times ten, plus two for 64-bit ARM). It still
  runs on the same phones and installs over 1.3.0.

## [1.3.0] - 2026-09-15

### Changed

- Rewrites read more like a person wrote them, in every tone and in Local,
  Cloud and Hybrid mode. All tones now share one set of writing rules: no
  added greetings, sign-offs, filler phrases, hype or em dashes, and no new
  facts or apologies the draft didn't have. Tones still sound different from
  each other.
- Rewrote the 14 built-in tone instructions. Persuasive and Marketing no
  longer invent claims or reach for words like "seamless". Academic keeps
  claims as certain as you wrote them. Confident drops "I think" and "maybe".
  Longer means fuller wording, not made-up detail. Tones you edited yourself
  are not changed.
- Small on-device models turn plain statements into "Could you…" questions
  much less often, and extra versions that a model labels "Variant 1:" are
  split properly.
- If a model hands your draft back unchanged, Rescripto asks it once more
  before showing the result. Light polish is left alone, since correct text
  can fairly come back the same.
- The on-device engine is now Rescripto's own llama.cpp plugin. It runs on the
  same llama.cpp release and CPU backends as before. The previous plugin was
  under a non-commercial license that ruled out F-Droid and other stores; the
  whole app is now Apache 2.0.
- Clearer wording across the app: errors say where to fix the problem, dates
  in backup and sync read normally, and several descriptions were corrected.

### Added

- Ollama and custom endpoint providers have a Models field. Before, they could
  be saved but never used, because there was nowhere to enter a model name.
  Other providers can list extra models there too.
- Release builds without signing keys now produce an unsigned APK, and APKs
  no longer carry Google's encrypted dependency block. Both are needed for
  F-Droid.

### Fixed

- WebDAV server passwords shorter than 8 characters were rejected, so those
  servers couldn't sync at all.
- Exporting or restoring a backup, and syncing, could fail without any
  message.
- Stopping a workflow showed "Cancelled." in red as if it had failed, and a
  failed workflow showed its error twice.
- Stopping a rewrite while the on-device model was still loading now stops it
  before generation starts.
- Removed the GPU acceleration switch. The engine has been CPU-only for a
  while, so it changed nothing.
- Removed the "Update checks" privacy switch for a feature the app doesn't
  have.
- "Get an Groq API key" and similar button labels, and a workflow example
  that mentioned a Proofread tone that doesn't exist.

## [1.2.10] - 2026-08-18

### Fixed

- Fixed Groq and Google Gemini cloud rewrite failing on every request. Both
  providers retired their previously default models on their end; Rescripto
  now defaults to their current models instead.
- Fixed OpenRouter showing "no cloud provider configured" even when it was
  fully set up — it had no default model to offer, so nothing was ever
  selectable.
- Fixed cloud rewrite and cloud voice both showing "the provider is
  rate-limiting requests, try again shortly" for a provider account that
  was actually out of credits or quota. That message is now shown only for
  a genuine rate limit; an out-of-quota response now says so and points to
  checking your plan with the provider.

## [1.2.9] - 2026-08-18

### Fixed

- Fixed a race between a rewrite and a workflow step that could load the
  wrong on-device model mid-generation, or let stopping one cancel the
  other.
- WebDAV sync now checks the server before pushing and warns instead of
  silently overwriting a copy from another device.
- Restoring a backup with "replace history" no longer risks losing existing
  history if the restore fails partway through.
- A database problem writing the network activity log can no longer fail an
  otherwise-successful cloud rewrite, model download, or sync.
- "Test connection" on the WebDAV sync screen no longer saves the server
  URL/username just by testing — only "Save" does.
- Workflows now retry and give up on a model refusal the same way a normal
  rewrite does, instead of treating a refusal as a successful step.
- Saving a cloud provider key can no longer leave it stored but unusable if
  the save is interrupted partway through.
- A model file that gets corrupted after installation is now detected and
  removed automatically, with a clear message to re-download it.
- Workflow step status now reflects what that step is actually doing (for
  example, "Sending to the provider…" for a cloud step) instead of generic
  text.
- Text shared into the app in quick succession is no longer at risk of one
  piece silently replacing another before it's used.

## [1.2.8] - 2026-08-18

### Fixed

- Fixed the on-device Llama and Qwen models answering a question- or
  request-shaped draft instead of rewriting it (for example, a draft asking
  for restaurant suggestions coming back as an answer instead of a
  rewritten draft). Every local model family now restates the rewrite task
  right next to the draft text, the way the Gemma models already did.
- Reinforced this with a worked example in the rewrite instructions and a
  clearer retry prompt when a first attempt doesn't come back as a rewrite.
- Existing voice models, rewrite models, settings, history, and backups are
  unaffected.

## [1.2.6] - 2026-08-15

### Changed

- Reworked in-app wording to be shorter, clearer, and more helpful throughout
  setup, rewriting, models, settings, privacy, providers, backup, and sync.
- Improved error messages so they explain what happened and what to try next.
- Simplified the rewrite result screen and removed technical generation
  statistics that were not useful during everyday writing.
- Updated the README and privacy descriptions to match the voice and release
  options that are actually available.

### Compatibility

- Existing voice models, rewrite models, settings, history, and backups remain
  compatible. No download or data migration is required.

## [1.2.5] - 2026-08-15

### Fixed

- Fixed recorded voice clips failing at transcription on some Samsung phones.
- Rescripto now reads its own 16 kHz mono WAV recordings directly before
  falling back to the general audio decoder.
- Existing voice models, rewrite models, settings, and history are preserved.

## [1.2.4] - 2026-08-15

### Fixed

- Fixed the release-only voice crash caused by Android's code optimizer
  renaming the Whisper progress callback used by native code.
- Voice startup now frees the loaded rewrite model first, keeping native
  memory use lower on phones such as the Galaxy A06.
- Whisper now starts on its compatible CPU path and returns initialization
  failures to the app instead of allowing a native exception to close it.

## [1.2.3] - 2026-08-15

### Fixed

- Fixed the Whisper JNI method names used when opening a downloaded voice
  model. This resolves the voice initialization failure after the native
  library preflight succeeds.
- Added a regression check for the JNI package-name encoding.

## [1.2.2] - 2026-08-15

### Fixed

- Made on-device voice loading use one explicit Android native-library path,
  so the voice preflight and model initialization do not load different copies
  of the same library.
- Voice errors now identify the failed loading stage and retain Android's
  sanitized linker details instead of always reporting a generic failure.

## [1.2.1] - 2026-08-15

### Fixed

- Made on-device text and voice models more reliable on Android 7.0+ 64-bit
  ARM phones. The app now loads a compatible CPU backend from the app's native
  library directory and uses newer CPU features only when the phone supports
  them.
- Replaced misleading model and voice compatibility messages with specific
  native-load and backend errors, including a retry path for voice input.
- Prevented long rewrite prompts from crashing native generation by filling
  the model context in safe batches.

### Changed

- Native libraries are extracted from the APK so Android can load the chosen
  CPU backend reliably on Samsung, Redmi, and similar devices.

## [1.2.0] - 2026-08-15

### Changed

- Refined the Android interface across rewriting, history, models, settings,
  privacy, providers, backup, and WebDAV flows.

## [1.1.2] - 2026-08-14

### Fixed

- SnackBar feedback (validation errors, engine errors, save confirmations)
  could silently fail to appear across most of the app. Root cause: several
  screens live inside their own nested `Scaffold` under the bottom
  navigation bar's outer `Scaffold`, and calling
  `ScaffoldMessenger.of(context)` from a screen's own `State` resolved
  ambiguously depending on where in that nesting the call sat. Every
  SnackBar in the app now goes through one explicit, app-wide messenger key
  instead.
- The Rewrite screen's processing-target indicator and "disabled in Privacy
  settings" banner could go stale after a Privacy toggle was changed on a
  different screen, until an unrelated action refreshed it. It now updates
  immediately.
- A cloud rewrite blocked by the network kill switch or the Cloud rewriting
  toggle no longer disappears from the Network log. It's recorded the same
  way every other blocked or completed request is.

## [1.1.1] - 2026-08-12

### Fixed

- Rewrite quality, cloud request routing, and voice engine selection issues
  found during hardening.

## [1.1.0] - 2026-08-12

### Added

- Android system integration: share text into Rescripto from any app via
  `PROCESS_TEXT` / `ACTION_SEND`, and a Quick Settings tile.
- WebDAV/Nextcloud sync, with per-section selection of what syncs.
- Scheduled local backups.
- Encrypted backup export, and import/restore with a preview step before
  anything is applied.
- Pro generation controls: per-tone top-P, top-K, repeat penalty, max
  output tokens, and stop sequences.
- Multi-step workflows, chaining rewrite steps into one saved pipeline.
- The audience editor, and the tone preset studio.
- Simple/Pro editor modes.

## Earlier history

Everything before 1.1.0 (the initial local rewrite engine, cloud provider
adapters, the network guard and privacy controls, onboarding, and the core
app architecture) predates this changelog. See `git log` or the
[commit history](https://github.com/Gr33nOps/Rescripto/commits/main) for
the full record.

[1.4.0]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.4.0
[1.3.4]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.3.4
[1.3.3]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.3.3
[1.3.2]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.3.2
[1.3.1]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.3.1
[1.3.0]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.3.0
[1.2.10]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.10
[1.2.9]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.9
[1.2.8]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.8
[1.1.2]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.1.2
[1.2.6]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.6
[1.2.5]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.5
[1.2.4]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.4
[1.2.3]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.3
[1.2.2]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.2
[1.2.1]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.1
[1.2.0]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.2.0
[1.1.1]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.1.1
[1.1.0]: https://github.com/Gr33nOps/Rescripto/releases/tag/v1.1.0
