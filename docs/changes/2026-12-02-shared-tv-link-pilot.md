# Link Apple TV through the staging service

A tvOS build with `ARC_SHARED_LINK_SERVICE` set offers **Link with phone** on the server
setup screen. Debug builds use staging. Release builds leave the setting empty by
default. Scan the QR in Arc web or enter the eight-digit code, approve it there and
then confirm the destination on the Apple TV.

The temporary key stays in memory using CryptoKit. The app verifies the numeric
code locally, follows no redirects for pairing, and checks the issued device session
on the confirmed HTTPS server before saving it using the Keychain. The staging
flow starts only when requested. This pass uses the confirmed HTTPS address for
playback.
