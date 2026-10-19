# Bilden för den visuella granskningen i sandlådan (steg 1b, docs/cloud/MOLNBYGGE.md).
# Microsofts bild har webbläsarna men inte Python-paketet. Hjulen laddas ner i förväg
# av betrodd kod med --require-hashes (sandlada_granskning.build_visual_image) och
# installeras här utan nät och med samma hashar. Containern körs sedan utan nät.
FROM mcr.microsoft.com/playwright/python:v1.64.0-noble@sha256:684df257a1fa0ef3fa288239819984008f560e8f8db5b635ee9e2a50cbcd2e23
COPY sandlada-visuell-krav.txt /tmp/krav.txt
COPY hjul/ /tmp/hjul/
RUN python3 -m pip install --no-cache-dir --break-system-packages --no-index --find-links /tmp/hjul \
        --require-hashes --no-deps -r /tmp/krav.txt \
 && rm -rf /tmp/krav.txt /tmp/hjul \
 && python3 -c "import playwright.sync_api"
