# Build with a reviewed Linux base image and YARA-X (yr) binary.
# Build/pull is an administrator action, never a job action.
ARG BASE_IMAGE=debian:bookworm-slim
FROM ${BASE_IMAGE}
USER 0:0
COPY yr /usr/local/bin/yr
RUN chmod 0755 /usr/local/bin/yr \
    && /usr/local/bin/yr --version \
    && mkdir -p /rules /scan /tmp \
    && chmod 1777 /tmp
LABEL org.unionlink.scanner="yara-x"
ENV HOME=/tmp LANG=C.UTF-8
USER 65532:65532
ENTRYPOINT ["/usr/local/bin/yr"]
CMD ["--version"]
