#!/usr/bin/env bash
# Gets the Flutter that CityFix is built with, for GitHub and for the Docker image:
#
#     tool/get_flutter.sh FOLDER
set -euo pipefail

version=3.50.4
# The commit of this version, so that nobody can put something else in its place.
commit=fd84ba6db81a704a5cc59ea539c3ecc244c930b3

git clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$1"
test "$(git -C "$1" rev-parse HEAD)" = "$commit"
"$1/bin/flutter" --version
