FROM nginx:stable-alpine@sha256:583b7f2fce1cdb8da5ad5c39ebd3c33b98b87d493190e548bdee1fa8c619c311
ARG BUILD_SHA=local
LABEL org.opencontainers.image.revision="${BUILD_SHA}"
COPY index.html /usr/share/nginx/html/index.html
HEALTHCHECK --interval=3s --timeout=2s --start-period=3s --retries=15 \
    CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1
