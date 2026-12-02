# Generate a .todorbit file with an AI assistant

Copy the [ready-to-use instructions](AI-INSTRUCTIONS.txt) and attach the
[v1 schema](schemas/todorbit-import-v1.schema.json). Give the assistant
your source material and identify facts that can be shared with that
service. Ask for the .todorbit file as an attachment or save the returned
JSON as UTF-8 with that extension. The instructions work in an ordinary
AI chat. Todorbit does not call the assistant.

In an enabled Todorbit build, choose **Smart Import instructions** from
the Windows Library or Android Workspace actions. Copy the offline
instructions, schema or minimal example. Use **Open .todorbit file** to
review the resulting draft. Check relationships, unverified facts and
any proposed dates before Apply. See the [specification](SPECIFICATION.md)
for supported fields and [validation](README.md) for local checks.
