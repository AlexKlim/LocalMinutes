# LocalMinutes

A macOS application that records a meeting and turns it into a document you
can actually use: a transcript, with the speakers separated, cleaned up,
summarised and, if you want, synced.

A prototype. The first version was written over six days in November 2025,
and development is ongoing.

## What it does

1. Records the meeting, taking both system audio and the microphone
2. Transcribes it on the device, using the Apple Speech framework
3. Works out who said what
4. Cleans up the raw transcript into readable text
5. Produces a summary
6. Optionally syncs the resulting documents to a server

It handles more than one language.

## Where each step runs

| Step | Where it runs |
|---|---|
| Recording | On the Mac |
| Transcription | On the Mac (Apple Speech framework) |
| Speaker diarization | On the Mac by default, see below |
| Summary | Apple's on-device model, or a language model server you choose |
| Transcript clean-up | A language model server you choose (skipped in on-device mode) |
| Sync | A server you choose, only if you use it |

The audio never leaves the Mac. What can leave it is text, and only to a
server you configure.

## Summaries and clean-up: three options

Chosen in **Settings**.

1. **Run everything on this Mac.** Turn on "Run everything on this Mac".
   Summaries come from Apple's on-device model (Foundation Models framework).
   No API key, no network and no sync. Transcript clean-up is skipped. Needs a
   Mac with Apple Intelligence turned on.
2. **Your own OpenAI-compatible server.** Enter a base URL and an API key.
   Requests go to `<URL>/chat/completions`, so any server that speaks that
   protocol works, including one running inside your own network, for example
   vLLM, Ollama or LiteLLM in front of a local model. The app requires a key,
   so use any placeholder if your server does not check one.
3. **Jitera's AI service.** Leave the URL empty. This is the default, and the
   service the prototype was first tried with.

If a server is configured but a summary request fails, the app falls back to
the on-device model.

## Sync

Sends the summary and the transcript to the configured server as documents.
It is optional, the app works fully without it, and it is turned off when
everything runs on the Mac. Today it works with Jitera's document sync.

## Who said what

The microphone and the system audio are kept as separate tracks next to the
mixed recording (`<name>_mic.m4a`, `<name>_system.m4a`). The microphone is
you, so it needs no diarization. Only the system track, the other people on
the call, is diarized. Without headphones the microphone also hears the
speakers. Words heard on both tracks at the same moment are taken as the
other side.

Speakers are assigned per word, not per phrase, so a phrase where the speaker
changes is split between them.

Click a speaker's name in the transcript to rename them. The app keeps that
voice on this Mac and labels it by name in later meetings. Renaming your own
lines sets the name used for the microphone from then on. Renaming does not
regenerate the summary.

Recordings made before the tracks were kept separate still work: the whole
mix is diarized, as before.

### Measuring it

`scripts/der.py` gives the diarization error rate (DER) of the app's
transcripts against your own labels:

1. Open a recording in Audacity and mark who speaks when on a label track,
   one label per turn, named after the person.
2. Export the labels (File > Export > Export Labels) to a file named after
   the recording: `Meeting_2026-12-14_10-00-00.txt` for
   `Meeting_2026-12-14_10-00-00.m4a`.
3. Run `uv run scripts/der.py labels/*.txt`.

It reads the transcripts from the app's store, scores only the labelled span
of each recording, and prints DER with its parts: missed speech, false alarm
and confused speakers. Names do not have to match, the script pairs speakers
up itself. A label file can cover only part of a meeting.

## Speaker diarization

There are four interchangeable backends, selected in `DiarizationManager`:

| Mode | Where it runs |
|---|---|
| `fluidAudio` | On the device, CoreML |
| `fluidAudioWithFallback` | On the device, falling back to the local server (default) |
| `pythonServer` | Local Flask service using pyannote, included in `PyannoteDiarization/` |
| `pyannoteCloud` | Hosted pyannote.ai API |

Diarization runs on the device by default. The hosted mode is there for
comparison only.

The local server loads `pyannote/speaker-diarization-3.1` by default. To use a
different pyannote-compatible model, including one fine-tuned on your own
recordings, change the model name in `diarization_server.py`. It runs on
Apple Silicon (MPS), CUDA or CPU.

## Running it

Requirements: macOS 26 or later, since transcription uses the current Speech
framework, and Xcode.

Open `LocalMinutes.xcodeproj` and run. Nothing else is needed for the default
setup. Then pick one of the three options above in **Settings**.

To use the local pyannote server instead:

```bash
cd PyannoteDiarization
./setup.sh            # needs Python 3.11 or 3.12, creates a venv
export HF_TOKEN=...   # accept the terms for pyannote/speaker-diarization-3.1 first
./start_server.sh     # listens on 127.0.0.1
```

Then set `mode` in `DiarizationManager` to `.pythonServer`.

To use the hosted API, put your pyannote.ai key in `PYANNOTE_API_KEY`.

## Status

A prototype. It works end to end and it is not a product. Every commit in
this repository is mine.
