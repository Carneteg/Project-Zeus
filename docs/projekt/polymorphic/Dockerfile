FROM node:22-alpine
WORKDIR /app

COPY package*.json ./
RUN npm install

COPY . .
RUN npm run build

ENV NODE_ENV=production
# Match createPolymorphicServer / .env.example default (not guide's sample 3000).
ENV PORT=8787
EXPOSE 8787

# Demo lab starts via tsx (kept in dependencies). Full tsc→node ship is a later step.
CMD ["npm", "start"]
