FROM node:22-alpine
ARG VERSION=dev
ENV VERSION=$VERSION NODE_ENV=production
WORKDIR /srv
COPY package.json server.js ./
USER node
EXPOSE 8080
CMD ["node", "server.js"]
