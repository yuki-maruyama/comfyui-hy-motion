# syntax=docker/dockerfile:1.6
# ComfyUI + HY-Motion1 (Tencent) with Nginx Basic Auth proxy
# Target: Sakura Internet "高火力DOK" (linux/amd64)

FROM pytorch/pytorch:2.4.1-cuda12.1-cudnn9-runtime

ARG DEBIAN_FRONTEND=noninteractive

# Optional: pin commits for reproducibility
ARG COMFYUI_REF=master
ARG HY_MOTION_REF=main

# Optional: download Qwen3 GGUF into the image (recommended if you want "no first-run download")
ARG WITH_QWEN_GGUF=1
ARG QWEN_GGUF_FILE=Qwen3-8B-Q4_K_M.gguf

# Optional: install fbxsdkpy (for FBX exporting node)
ARG WITH_FBXSDKPY=1

# Hugging Face (optional): if models are gated, pass a token via BuildKit secret (recommended),
# or as HF_TOKEN build-arg (NOT recommended because it can end up in image history/layers)
ARG HF_TOKEN=""

ENV PIP_DISABLE_PIP_VERSION_CHECK=1 \
  PYTHONUNBUFFERED=1 \
  HF_HOME=/opt/hf \
  HF_HUB_ENABLE_HF_TRANSFER=1

RUN apt-get update && apt-get install -y --no-install-recommends \
  git git-lfs curl ca-certificates \
  ffmpeg libgl1 libglib2.0-0 \
  build-essential \
  nginx apache2-utils tini \
  && rm -rf /var/lib/apt/lists/* \
  && git lfs install

WORKDIR /opt

# --- ComfyUI ---
RUN git clone https://github.com/comfyanonymous/ComfyUI.git /opt/ComfyUI
WORKDIR /opt/ComfyUI
RUN git checkout "${COMFYUI_REF}" || true
RUN pip install --no-cache-dir -r requirements.txt

# --- Custom Nodes: HY-Motion1 ---
RUN mkdir -p /opt/ComfyUI/custom_nodes \
  && git clone https://github.com/jtydhr88/ComfyUI-HY-Motion1.git /opt/ComfyUI/custom_nodes/ComfyUI-HY-Motion1 \
  && (cd /opt/ComfyUI/custom_nodes/ComfyUI-HY-Motion1 && git checkout "${HY_MOTION_REF}" || true) \
  && pip install --no-cache-dir -r /opt/ComfyUI/custom_nodes/ComfyUI-HY-Motion1/requirements.txt

# HF CLI + faster downloader
# Pin HF Hub to <1.0 to satisfy transformers' requirement from ComfyUI
RUN pip install --no-cache-dir -U "huggingface_hub[cli]>=0.34.0,<1.0" hf_transfer

# --- Download models into image ---
# HY-Motion weights (Tencent)
# NOTE: if Hugging Face requires auth for your account, use a BuildKit secret (see README).
RUN mkdir -p /opt/ComfyUI/models/HY-Motion/ckpts/tencent \
  && ( \
  if [ -n "${HF_TOKEN}" ]; then export HUGGINGFACE_HUB_TOKEN="${HF_TOKEN}"; fi; \
  huggingface-cli download tencent/HY-Motion-1.0 \
  --local-dir /opt/ComfyUI/models/HY-Motion/ckpts/tencent \
  )

# Qwen3-8B GGUF (optional)
RUN if [ "${WITH_QWEN_GGUF}" = "1" ]; then \
  mkdir -p /opt/ComfyUI/models/HY-Motion/ckpts/GGUF && \
  ( \
  if [ -n "${HF_TOKEN}" ]; then export HUGGINGFACE_HUB_TOKEN="${HF_TOKEN}"; fi; \
  huggingface-cli download Qwen/Qwen3-8B-GGUF "${QWEN_GGUF_FILE}" \
  --local-dir /opt/ComfyUI/models/HY-Motion/ckpts/GGUF \
  ); \
  fi

# Optional: FBX SDK (adds another PyPI index)
RUN if [ "${WITH_FBXSDKPY}" = "1" ]; then \
  pip install --no-cache-dir fbxsdkpy --extra-index-url https://gitlab.inria.fr/api/v4/projects/18692/packages/pypi/simple; \
  fi

# Nginx: remove default site
RUN rm -f /etc/nginx/sites-enabled/default || true

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# DOK will hit this port (HTTP)
EXPOSE 8188

ENV NGINX_PORT=8188 \
  COMFY_PORT=8189 \
  LISTEN=127.0.0.1 \
  COMFYUI_EXTRA_ARGS="--disable-auto-launch" \
  BASIC_AUTH_REALM="ComfyUI" \
  BASIC_AUTH_ENABLED=1

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/docker-entrypoint.sh"]
