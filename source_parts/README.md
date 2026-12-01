# Source archive parts

The Godot project is stored as ordered Base64 text chunks in this folder so CI can reconstruct the archive. The workflow concatenates `part*.b64`, decodes the gzip tar archive, and verifies SHA-256 before extraction.

SHA-256: `f0b93cf7f3b29eb9d47f73ad81dc4142d1ab834fb8276427d61283ce34a6f979`

Do not edit, reorder, or rename the numbered part files independently. Update the complete archive and checksum together when the source changes.
