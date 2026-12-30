# styx-packages

Builds static Go binaries for [moondial](https://github.com/gtk32/moondial) and [wifitui](https://github.com/shazow/wifitui) into a single `scratch` image. Import in your bootc image:

```dockerfile
COPY --from=ghcr.io/gtk32/styx-packages:latest /usr/bin/moondial /usr/bin/moondial
COPY --from=ghcr.io/gtk32/styx-packages:latest /usr/bin/wifitui /usr/bin/wifitui
```
