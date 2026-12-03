FROM alpine:3.24 AS build
RUN apk update && \
  apk add curl git musl-dev linux-headers make bzip2 ocaml gcc
WORKDIR /home/sandworm
RUN curl -fsSL https://github.com/ocaml/dune/releases/download/3.25.0/dune-3.25.0.tbz -o dune.tar.bz2 && \
  tar xf dune.tar.bz2 && \
  cd dune-* && \
  make release && \
  make PREFIX=/home/sandworm/.local install && \
  cd .. && \
  rm -rf dune-*
COPY . .
# There is a bug that makes Dune believe the lock file is out of date.
# This is not the case, thus we disable the check by removing the hash from
# the lock file as a (temporary) workaround
RUN sed -i /dependency_hash/d dune.lock/lock.dune
RUN apk add $(PATH=/home/sandworm/.local/bin:$PATH dune show depexts 2>&1)
RUN PATH=/home/sandworm/.local/bin:$PATH dune build --release

FROM alpine:3.24 AS run
RUN apk update && apk add --update libev gmp git
WORKDIR /app
COPY --from=build /home/sandworm/static static
COPY --from=build /home/sandworm/metadata.json ./metadata.json
COPY --from=build /home/sandworm/_build/install/default/bin/sandworm /bin/sandworm
EXPOSE 80
CMD ["sandworm", "serve", "--port", "80"]
