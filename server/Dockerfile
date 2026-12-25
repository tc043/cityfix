# The server, with the app for browsers in it. Build it from the folder above, since it needs all of the code:
#   docker build -f server/Dockerfile -t cityfix .
FROM debian:trixie-slim AS build
RUN apt-get update && apt-get install --yes --no-install-recommends ca-certificates curl git unzip xz-utils
COPY tool/get_flutter.sh /
RUN /get_flutter.sh /flutter
ENV PATH=/flutter/bin:$PATH
WORKDIR /src
COPY . .
RUN flutter pub get --enforce-lockfile && flutter build web --wasm --no-pub --no-web-resources-cdn
WORKDIR /src/server
# This brings SQLite along, as a library beside the program.
RUN dart pub get --enforce-lockfile && dart build cli --output /out

FROM debian:trixie-slim
COPY --from=build /out/bundle /opt/cityfix
COPY --from=build /src/build/web /opt/cityfix/web
RUN useradd --uid 10001 cityfix && install -d -o cityfix -m 700 /data /backups
USER cityfix
ENV PATH=/opt/cityfix/bin:$PATH CITYFIX_DATA=/data/cityfix.db
VOLUME /data /backups
EXPOSE 8080
ENTRYPOINT ["cityfix_server"]
CMD ["serve", "--web", "/opt/cityfix/web"]
