# Source archive parts

The Godot project is stored as ordered Base64 text chunks in this folder so CI can reconstruct the binary archive without corruption.

The Android workflow concatenates `part*.b64`, decodes the gzip tar archive, and verifies SHA-256 before extraction:

`bc6710f6eaaa205434b6c81da66477557737a8f930a00e5ec3ca4859ac4d40f4`

Do not edit, reorder, or rename the numbered part files independently. Update the complete archive and checksum together when the source changes.
