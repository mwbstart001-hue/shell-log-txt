FROM alpine:3.19

LABEL maintainer="converter-team"
LABEL version="1.0.0"
LABEL description="批量TXT转MD格式转换工具"

RUN apk add --no-cache \
    bash \
    coreutils \
    findutils \
    tzdata \
    && cp /usr/share/zoneinfo/Asia/Shanghai /etc/localtime \
    && echo "Asia/Shanghai" > /etc/timezone \
    && apk del tzdata

WORKDIR /app

COPY repo/src/convert.sh /usr/local/bin/convert.sh

RUN chmod +x /usr/local/bin/convert.sh \
    && mkdir -p /data /backup

VOLUME ["/data", "/backup"]

WORKDIR /data

ENTRYPOINT ["/usr/local/bin/convert.sh"]

CMD ["-h"]
