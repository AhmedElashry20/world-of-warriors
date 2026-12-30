# A game machine: the keeper of matches (ops/supervisor.py), which starts a process for each match.
# The game's server itself is not in the image: its builds are mounted, so a new version is put beside
# the old one without stopping a match. From the repository's root:
#   docker build -f backend/ops/Dockerfile -t wow-game .
#   docker run --network host --env-file /etc/wow/game.env -v /srv/wow/builds:/builds:ro -v wow-work:/work \
#       --stop-timeout 1000 --restart unless-stopped wow-game --slots 8
# The host's network: a UDP port for each match, and no address translation in the way of every shot.
# --stop-timeout: longer than --drain-most, so that `docker stop` lets the matches end.
# (The same Linux family the server is built on: see unreal/Tools/build_server.sh.)
FROM ubuntu:22.04
RUN apt-get update && apt-get install -y --no-install-recommends python3 ca-certificates && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home wow && mkdir /work && chown wow /work
WORKDIR /srv/wow
COPY backend/__init__.py backend/__init__.py
COPY backend/ops backend/ops
USER wow
ENV PYTHONUNBUFFERED=1
VOLUME /work
HEALTHCHECK --interval=15s --timeout=4s --start-period=30s CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:9400/health', timeout=3)"]
ENTRYPOINT ["python3", "-m", "backend.ops.supervisor", "--builds", "/builds", "--work", "/work", "--port", "7800", "--echo", "7700", "--metrics", "127.0.0.1:9400"]
