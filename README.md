# Swatch — the dominant colours of any image, in your terminal

[![CI](https://github.com/monsefknk/Swatch/actions/workflows/ci.yml/badge.svg)](https://github.com/monsefknk/Swatch/actions/workflows/ci.yml)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

Point Swatch at a screenshot, a logo or a photo and it prints the colours the image is made of. You get them most common first, with how much of the image each covers. Each comes as a hex code and RGB values, with a colour block right in the terminal. It can also print them as CSS custom properties, a SwiftUI `Color` extension or JSON, ready to paste into a project.

![swatch on the example image](screenshots/sunset.png)

That's [the example image](examples/sunset.png) in this repo. It's made of five flat colours, and Swatch gets every one exactly.

<!-- GIF placeholder: swatch on a few app screenshots -->

## Features

- **Colours that are really in the image.** Swatch finds more clusters than you asked for, joins near-duplicates, and keeps the most common. Ask a five-colour image for three colours and you get three of its five, not blends of them, such as an orange made from red and yellow.
- **Shares:** how much of the image each colour covers. Slivers under 0.5%, such as anti-aliased edges, are left out.
- **Perceptual:** clustering happens in CIE Lab, so colours that look alike are grouped together.
- **Reproducible:** a fixed seed means the same image always gives the same palette.
- **Transparent pixels are ignored**, so a logo's background doesn't become its main colour.
- **Any format ImageIO reads:** PNG, JPEG, HEIC, TIFF, GIF, WebP and more.
- **Output for your project:** `--css`, `--swift` or `--json`.

## Install

With [Homebrew](https://brew.sh):

```bash
brew install monsefknk/tap/swatch
```

Or download `swatch-macos-universal.tar.gz` from the [latest release](https://github.com/monsefknk/Swatch/releases/latest), then:

```bash
tar -xzf swatch-macos-universal.tar.gz
sudo mv swatch /usr/local/bin/
```

If macOS refuses to run the downloaded binary (it isn't notarized), clear the download flag:

```bash
xattr -d com.apple.quarantine /usr/local/bin/swatch
```

## Usage

```bash
swatch logo.png                  # up to 6 colours with terminal swatches
swatch screenshot.png --count 3  # up to 3
swatch photo.heic --css          # :root { --swatch-1: #183459; … }
swatch icon.png --swift          # extension Color { static let swatch1 = Color(red: …) }
swatch image.jpg --json          # hex, red, green, blue and share
```

The colour blocks use 24-bit colour, which most current terminals show, among them iTerm2, Ghostty, WezTerm and the VS Code terminal. If yours shows them in the wrong colours, `--no-color` leaves them out. The hex codes are the same in every terminal.

## How it works

1. ImageIO decodes the image, and Swatch draws it at most 128 pixels across in sRGB. Pixels are sampled, not blended, so edges don't invent colours.
2. Opaque pixels are converted to CIE Lab (D65) and clustered with k-means++ (seeded with SplitMix64). It uses twice as many clusters as you asked for, at least 8 and at most 16.
3. Clusters closer than ΔE 10 are joined. The rest are sorted by size, and each colour is the average of its pixels in sRGB.

`swift test` runs 10 tests on generated images whose colours and proportions are known:
- exact colours and shares;
- one-colour images;
- transparency;
- `--count` keeping the most common colours;
- slivers;
- reproducibility;
- errors;
- Lab against reference values;
- the CSS and Swift output.

## Build from source

```bash
swift build -c release
sudo cp .build/release/swatch /usr/local/bin/
```

Needs macOS 13 or later and Xcode 16 or later.

## Roadmap

- [ ] `--contrast`: which pairs of swatches pass WCAG for text
- [ ] Several images at once, with one palette across all of them
- [ ] Output as an Adobe swatch exchange file (`.ase`) and a macOS colour list (`.clr`)

## Known limitations

- **Gradients and photos** give representative colours, not every shade. Ask for a larger `--count` to see more.
- **Wide-gamut images** (Display P3) are converted to sRGB, so very saturated colours are clipped to the nearest sRGB colour.
- **macOS only:** decoding uses ImageIO.
- **The release binary isn't notarized.** See [Install](#install) for the one-line fix.

## Contributing

Bug reports and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). If Swatch gets an image wrong, attach the image if you can share it.

## License

MIT © Monsef Kounka
