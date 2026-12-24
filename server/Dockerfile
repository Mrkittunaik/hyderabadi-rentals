FROM node:24-alpine
WORKDIR /srv
COPY server.mjs ./
COPY gateways ./gateways
COPY public ./public
RUN mkdir /data && chown node:node /data
ENV DATA_DIR=/data PORT=4020 NODE_ENV=production NODE_NO_WARNINGS=1
USER node
EXPOSE 4020
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --start-interval=2s CMD wget -qO- http://127.0.0.1:4020/health || exit 1
CMD ["node", "server.mjs"]
