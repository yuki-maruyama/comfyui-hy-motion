# ComfyUI + Tencent HY-Motion1 Docker (Basic Auth included) for さくら「高火力DOK」

This builds a **linux/amd64** Docker image with:
- ComfyUI
- `ComfyUI-HY-Motion1` custom node
- HY-Motion weights pre-downloaded
- (optional, default ON) Qwen3-8B **GGUF** pre-downloaded
- **Nginx reverse proxy with Basic Auth** in front of ComfyUI (HTTP-only)

> Important: DOK terminates TLS outside the container. Inside the container, traffic is HTTP.

---

## Build

```bash
DOCKER_BUILDKIT=1 docker build --platform=linux/amd64 -t comfy-hy-motion:latest .
```

### Disable Qwen3 GGUF download (smaller image)
```bash
DOCKER_BUILDKIT=1 docker build --platform=linux/amd64 \
  --build-arg WITH_QWEN_GGUF=0 \
  -t comfy-hy-motion:latest .
```

---

## Run (local NVIDIA)

```bash
docker run --rm --gpus all -p 8188:8188 \
  -e BASIC_AUTH_USER=admin \
  -e BASIC_AUTH_PASS='change-me' \
  comfy-hy-motion:latest
# open http://localhost:8188
```

---

## Environment variables (Basic Auth)

### Required (when BASIC_AUTH_ENABLED=1)
- `BASIC_AUTH_USER` : plain username
- `BASIC_AUTH_PASS` : plain password

### Optional
- `BASIC_AUTH_ENABLED` : `1` (default) / `0` (disable auth)
- `BASIC_AUTH_REALM` : realm string (default `ComfyUI`)

---

## Ports

- External (DOK): `NGINX_PORT` (default `8188`)
- Internal (ComfyUI): `COMFY_PORT` (default `8189`)

---

## Outputs as downloadable artifacts (DOK)

If `SAKURA_ARTIFACT_DIR` is set by the platform, the entrypoint will symlink:
- `/opt/ComfyUI/output` -> `${SAKURA_ARTIFACT_DIR}/output`
- `/opt/ComfyUI/input`  -> `${SAKURA_ARTIFACT_DIR}/input`

So you can easily download generated files from the DOK UI.

---

## Notes

- If Hugging Face download requires auth, prefer BuildKit secrets rather than build-arg `HF_TOKEN`
  (to avoid leaking secrets in image history).

