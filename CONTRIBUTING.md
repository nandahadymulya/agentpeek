# Contributing

Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Pull requests

`main` takes changes only through a pull request.

1. Fork the repository and branch from the latest `main`: `feat/topic`, `fix/topic` or `chore/topic`.
2. Open a pull request into `main`. Keep it to one topic and say what it changes and why.
3. The title becomes the commit on `main`, so write it like `fix: count each folder once`.
4. The maintainer squash merges it when every check is green.

## Build

Needs macOS 26 and Xcode 26 or its command line tools. The app is in `Sources/AgentPeek`.

```sh
./build.sh
open AgentPeek.app
```

## Tests come first

1. Write a test for the change in `Tests` and see it fail.
2. Change the code until the test passes.
3. Clean up, and run everything again:

```sh
swift test
Tests/install-test.sh
swift format lint --strict --recursive Package.swift Sources Tests
```

`swift format -i --recursive Package.swift Sources Tests` fixes the layout. For a bug, the first test is one that shows the bug. GitHub Actions runs all of this on every pull request, and also checks that the app stays under 700 KB.

## Before you commit

[gitleaks](https://github.com/gitleaks/gitleaks) checks every commit for secrets. `./build.sh` turns the hook on, and you install gitleaks once:

```sh
brew install gitleaks
```

GitHub Actions scans the whole history on every push, except when only Markdown files changed. The hook checks those too.

## Release

Only the maintainer releases, by pushing a new version tag from `main`. GitHub Actions builds the app and publishes it, and the install command picks it up. Never move or reuse a tag.

```sh
git switch main && git pull
git tag vX.Y.Z
git push origin vX.Y.Z
```

## License

Contributions are released under the [MIT license](LICENSE).

<sub>Claude, OpenAI, Gemini, Grok and their logos are trademarks of their owners. AgentPeek is not affiliated with any of them. The Claude picture is the one in CorePeek, the OpenAI and Gemini shapes come from [Simple Icons](https://simpleicons.org) (CC0), and the Grok shape from [grok.com](https://grok.com).</sub>
