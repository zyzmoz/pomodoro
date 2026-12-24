FROM node:24-bookworm-slim AS deps

WORKDIR /app

COPY package*.json ./
RUN npm ci

COPY . .

FROM deps AS test

RUN npm run test --if-present

FROM test AS build

RUN npm run build && test -s dist/index.html

FROM nginx:stable-alpine

RUN apk update && apk upgrade --no-cache

COPY --from=build /app/dist/ /usr/share/nginx/html/
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
