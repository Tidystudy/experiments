# Environment for re-running the experiments.
# R with jsonlite, Python 3 with cryptography, OpenSSL 3, coreutils.
FROM rocker/r-ver:4.4.2@sha256:df26749182af64d5263bf64149d51a427b476ed28c4e046997143be3f97fdd7c

RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 python3-cryptography openssl \
 && rm -rf /var/lib/apt/lists/*

RUN install2.r --error jsonlite

ENV PYTHONDONTWRITEBYTECODE=1
WORKDIR /work
CMD ["bash", "run-all.sh"]
