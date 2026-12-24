# Build it from the folder above, since the server needs ../shared:
#   docker build -f server/Dockerfile -t cityfix .
FROM dart:3.14 AS build
WORKDIR /src
COPY shared shared
COPY server server
WORKDIR /src/server
# This brings SQLite along, as a library beside the program.
RUN dart pub get --enforce-lockfile && dart build cli --output /out

FROM debian:trixie-slim
COPY --from=build /out/bundle /opt/cityfix
RUN useradd --uid 10001 cityfix && install -d -o cityfix -m 700 /data
USER cityfix
ENV PATH=/opt/cityfix/bin:$PATH CITYFIX_DATA=/data/cityfix.db
VOLUME /data
EXPOSE 8080
ENTRYPOINT ["cityfix_server"]
CMD ["serve"]
