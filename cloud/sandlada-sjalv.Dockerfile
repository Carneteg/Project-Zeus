# Självbyggets sandlåda (211, docs/plan/SJALVBYGGE.md): Python 3.12 och Node 22 för Zeus egna prov
# (python -m unittest discover -s cloud och Kommandobryggans node-prov). Båda basbilderna är låsta med digest,
# samma som sandlådan (cloud/sandlada.py) och projektbyggaren (cloud/projektbygge.py) använder. Bilden byggs
# av betrodd kod före alla nycklar (cloud/sjalvbygge.build_image, taggen härleds ur den här filen) och
# containern körs sedan utan nät, utan nycklar, utan capabilities och som en oprivilegierad användare.
FROM node:22-bookworm-slim@sha256:4b150b48b4116e2a22f2c39cc27025fbf4f153e2078fd3b14d159fdb5c7279da AS node
FROM python:3.12-slim@sha256:a6e34c598f2467ed0e9a8d349809fcd8b5c603269512df273a0bb1784edc11b1
COPY --from=node /usr/local/bin/node /usr/local/bin/node
# git och openssl behövs av molnets prov (lokala bare-repon, appnyckelns signatur med en provnyckel).
# Paketen kommer från Debians signerade arkiv; apt kontrollerar signaturerna.
RUN apt-get update \
 && apt-get install -y --no-install-recommends git openssl \
 && rm -rf /var/lib/apt/lists/* \
 && node --version && python3 --version && git --version
ENV PYTHONDONTWRITEBYTECODE=1
