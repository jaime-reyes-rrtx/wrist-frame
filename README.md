# WristFrame

> Note: This project was created with OpenAI's Codex.

WristFrame is a simple iPhone and Apple Watch companion app for preparing images as Apple Watch wallpapers or full-screen watch reference images.

The iPhone app imports images, lets you crop, pan, zoom, and rotate them against an Apple Watch Ultra-style frame, renders the edited result to a watch-sized image, saves it locally, and syncs the saved library to the Watch app. The Watch app caches received images locally and displays them full-screen with Digital Crown navigation.

## Features

- Import images from inside the iPhone app with `PhotosPicker`.
- Receive shared images through an iOS Share Extension.
- Edit images with pan, zoom, and rotation controls.
- Render saved images to a `410 x 502` Apple Watch Ultra target canvas.
- Store saved images and metadata locally.
- Sync image metadata and files to Apple Watch with WatchConnectivity.
- Cache images on Apple Watch so the Watch app works after sync without the phone nearby.
- Browse images on Apple Watch with the Digital Crown.
- Remember the last selected watch image.

## Project Structure

- `WristFrame/` - iPhone app source, image editor, local gallery, and WatchConnectivity sender.
- `WristFrame Watch App/` - watchOS app source, receiver, cache handling, and full-screen viewer.
- `WristFrameShareExtension/` - iOS share extension for importing images from Photos, screenshots, and other apps.
- `Shared/` - shared metadata models and local image storage.
- `scripts/` - archive/export/upload helper scripts for TestFlight deployment.

## Build

Open `WristFrame.xcodeproj` in Xcode and use these schemes:

- `WristFrame` for the iPhone app, including the embedded Watch app and share extension.
- `WristFrame Watch App` for running the Watch app directly in a paired watch simulator.

The project uses standard Apple frameworks only:

- SwiftUI
- PhotosUI
- UniformTypeIdentifiers
- WatchConnectivity

No third-party dependencies are required.

## Simulator Testing

For WatchConnectivity testing, use a paired iPhone and Apple Watch simulator. Launch the Watch app first, then launch the iPhone app and tap the sync button if needed.

The Watch app clamps Digital Crown navigation at the first and last image. This keeps the implementation simple and predictable.

## Deployment

The deployment helper mirrors the archive/export/upload workflow used in other local projects.

```zsh
cd ~/Repos/wrist-frame/WristFrame
./scripts/build-and-upload.sh --skip-upload
```

To upload to TestFlight, configure App Store Connect API credentials in your shell:

```zsh
export ASC_KEY_ID="your-key-id"
export ASC_ISSUER_ID="your-issuer-id"
export ASC_KEY_PATH="$HOME/AuthKey_your-key-id.p8"
```

Then run:

```zsh
./scripts/build-and-upload.sh
```

The script archives the `WristFrame` scheme, exports an `.ipa`, and uploads through `xcodebuild -exportArchive` when upload is enabled.

## Signing and Capabilities

Before shipping, confirm signing and capabilities in Xcode for all targets:

- `WristFrame`
- `WristFrameShareExtension`
- `WristFrame Watch App`

The iPhone app and share extension use the app group:

```text
group.io.sandybrook.WristFrame
```

The iPhone and Watch apps use WatchConnectivity and must remain configured as companion apps with matching bundle metadata.

## License

This project is open source under the MIT License. See `LICENSE`.
