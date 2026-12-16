# Ask about a YouTube video

[Watch the NASA video](https://www.youtube.com/watch?v=RrkH0jfX-4Y&t=258s) · [Inspect the exact model input](../Tests/Fixtures/endeavour-context.jpg) · [Read the saved replies](evidence/flight.json)

## Try it in Cuefin on your Mac

1. [Install Cuefin](RUNBOOK.md#install) and connect a model that accepts images. Allow Screen Recording when you are ready.
2. Right-click the menu-bar icon and choose **Try a YouTube question…**. This opens the NASA video in your default browser at 4:18, pins the panel and prepares a draft in Guide mode. It leaves your screen sharing choice unchanged. Finish an existing draft first.
3. Pause the video around **4:24**. Open the description. Drag the Cuefin title out of the way or shrink the panel by its lower-right grip.
4. Select **Select area**. Edit the draft if you like, then send it and draw a box around the video, title and description. Keep unrelated browser tabs and account details outside the box.
5. Try “Where was the jet headed, and when did this flight happen?” Share the relevant area again. You can move and resize the panel while the reply arrives. Click the pin again to let Cuefin hide on an outside click.

Cuefin sees a still image taken when you ask. It has no access to the video's soundtrack, transcript or other timestamps unless you make that context visible. Screen mode, your question, recent conversation and provider settings determine what goes to the model. **No screen** leaves out the image.

## What happened

We used Cuefin’s Swift probe with a local Qwen3-VL-2B-Instruct Q8_0 model and the [4:24 frame, title and NASA description](../Tests/Fixtures/endeavour-context.jpg). This test input is a browser rendering of public NASA material. It contains no personal desktop data. The probe sent a JPEG and a typed question for each test.

> What kind of jet is this, and what is it carrying?

> This is a NASA 747 Shuttle Carrier Aircraft, and it is carrying the space shuttle Endeavour.

For the same frame, the model also returned the correct destination and flight date, Los Angeles on September 21, 2012. [NASA’s article](https://www.nasa.gov/centers-and-facilities/armstrong/on-shuttle-endeavours-anniversary-nasa-armstrong-looks-ahead/) confirms both.

### What the model got wrong

When asked what was on top and why, using the [image alone](../Tests/Fixtures/endeavour.jpg), the same model incorrectly claimed the flight was for a launch. **This was a ferry flight.** With the title and description visible, it identified Endeavour and Los Angeles. Its phrase “for a public viewing” is less precise than NASA’s account of transfer to the California Science Center. The comparison is one example. Check claims against the source.

### Repeat the model test

Follow the [llama.cpp setup](VERIFICATION.md#a-real-local-vision-request) and run the following in the repository root. You can substitute any [vision provider](PROVIDERS.md) and its settings. The question comes from standard input. The probe reads no Keychain entries or live screens.

```sh
swift build -c release --product cuefin-probe
printf '%s\n' 'What kind of jet is this, and what is it carrying?' |
  CUEFIN_KEY='' CUEFIN_BASE_URL=http://127.0.0.1:18299/v1 CUEFIN_MODEL=qwen3-vl \
  .build/release/cuefin-probe compatible --ask Tests/Fixtures/endeavour-context.jpg
```

The [Mac replay test](../Tests/CuefinMacTests/FlightReplayTests.swift) passes that example through the app using a fixture reader and recorded model response. The test exercises the real window, question handling, resizing and completed chat without granting desktop access or spending API credits. The Mac workflow uploads the panel renders in the `flight` directory of its gallery artifacts.

## Media credits

NASA Armstrong Flight Research Center, *Shuttle Endeavour’s Last Flight Was 10 Years Ago*, September 2022. The [NASA article with its YouTube embed](https://www.nasa.gov/centers-and-facilities/armstrong/through-nasas-lens-capturing-space-shuttle-endeavours-move-to-la/) identifies the same 5:02 video. The example uses an 11-second silent excerpt starting at 4:18, a frame at 4:24, and text from the [NASA Image and Video Library](https://images.nasa.gov/details/AFRC-2022-13856-4-SCA-Endeavour%20LAX%20Anniversary%20-%20FINAL-40mbs).

The footage and description are NASA material provided for educational use under [NASA's media guidelines](https://www.nasa.gov/nasa-brand-center/images-and-media/). Cuefin is independent of NASA and YouTube. The project’s MIT software license does not grant rights in third-party marks or source media.
