FROM node:20-alpine
WORKDIR /app
COPY package.json server.js ./
VOLUME ["/data"]
ENV PORT=18550
ENV DATA_DIR=/data
EXPOSE 18550
CMD ["node", "server.js"]
