# flutter-auto-test

[Tiếng Việt](./README.md) · **English**

![The inbox screen of a Flutter app. Its search box is 42pt tall; the design says 38pt.](./docs/images/hero.png)

This screen has two bugs. `flutter analyze` looked at it and said: *No issues found!*

The first one is in the picture: the search box is 4pt taller than the design. The second one no screenshot will show you: tap **Gửi** (Send) twice, quickly, and it sends two messages.

This is a [Claude Code](https://docs.anthropic.com/en/docs/claude-code/skills) skill for finding bugs like these. It opens your app in a simulator, taps around, reads the logs, measures the screen, and points at the line to fix.

## What it does about those two

It measures the search box on the actual screenshot instead of eyeballing it:

```console
$ measure-box.py demo.png --width 390 --at 300,125 --expect 358x38
358.0x42.0pt tại (16.0,111.0) nền #F1F3F6
❌ thiết kế 358x38 → lệch +0.0 x +4.0          # design says 38, off by +4
```

It fixes the Send button, writes a test, then **takes the fix back out** to see whether the test goes red. A test that stays green wasn't guarding anything:

```console
$ red-green.sh --test test/send_button_test.dart --src lib/send_button.dart
── có fix: phải XANH                            # with the fix: must be green
  ✅ xanh
── bỏ fix (HEAD): phải ĐỎ                       # without it: must be red
  bấm Gửi hai lần chỉ gửi một tin [E]
✅ đỏ khi bỏ fix, xanh khi có fix → test canh được bug
```

The scripts print in Vietnamese, and the skill's own instructions are in Vietnamese too. You can talk to Claude in English.

## Install

```bash
git clone https://github.com/sonhai88/flutter-auto-test-skill.git ~/.claude/skills/flutter-auto-test
pip3 install pillow numpy pyyaml
```

Restart Claude Code in your Flutter project and talk to it the way you'd talk to a tester:

| You say | It does |
|---|---|
| "Check the login screen" | Reads the code; if a simulator is running, opens the screen and tries it |
| "Does this match Figma?" plus a link | Captures the real screen and compares it with the design, part by part |
| "Hook this API up to the list screen" | Calls the server first and tells you where the docs and the responses disagree |
| "Fix the double-tap double-send bug" | Fixes it, writes a test, and proves the test catches that exact bug |
| "Did anything break since last time?" | Replays the saved cases and names the ones that just failed |

Tapping in a simulator needs [Maestro](https://github.com/mobile-dev-inc/maestro). With [idb](https://github.com/facebook/idb) installed, iOS gets much faster. Comparing with Figma needs the Figma MCP server.

## Where it's strict

- A tap that changes nothing on screen is a **failure**, not "tapped".
- Wrong app in front, or a simulator another session is using: it **stops** before touching anything.
- If it has to hack your code to reach a state, it restores it **byte for byte**, and can't report done until it has.
- Code that isn't pushed **isn't done**, because the tester would get the old build.
- Tell it "that's not a bug" and it proposes a note so it won't flag it again.

## What it can't do

It can't tell whether the app feels good, it won't stumble on odd bugs the way a person poking around does, and it won't decide for you that a build is ready to ship. It also only runs on simulators and emulators: push notifications to a killed app, payments and the microphone still need a real phone.

The default code rules assume Riverpod, Dio, GoRouter and one particular design system. If your app uses something else, copy [`projects/_template.yaml`](./projects/_template.yaml) and adjust it.

## More

- [SKILL.md](./SKILL.md): the full procedure Claude follows (Vietnamese)
- [Details](./docs/DETAILS.en.md): false-positive filtering, configuration, roadmap
- [CHANGELOG](./CHANGELOG.md) (Vietnamese)

[MIT](./LICENSE) · [@sonhai88](https://github.com/sonhai88)
