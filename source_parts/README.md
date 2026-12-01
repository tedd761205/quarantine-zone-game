# Source archive parts

The Godot project is stored as ordered Base64 text chunks in this folder so CI can reconstruct the archive. The workflow concatenates `part*.b64`, decodes the gzip tar archive, and verifies SHA-256 before extraction.

SHA-256: `44b5e4010923bd3d95a639636ad9455537d5c8286e3c693a1e1fac30aa1fc144`

Do not edit, reorder, or rename the numbered part files independently. Update the complete archive and checksum together when the source changes.
