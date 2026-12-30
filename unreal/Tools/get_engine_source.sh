#!/bin/sh
# Gets the engine's source, which a dedicated server is built with (the Launcher's engine has no server
# in it). From version 5.9 its repository is open to anybody: no Epic account tied to GitHub is needed.
# Downloading it is accepting Epic's licence, so a person runs this and says yes; nothing else in this
# repository ever starts it.
# Usage: sh Tools/get_engine_source.sh [folder, default ~/UnrealEngine-5.9]
# Needs a lot of room (300 GB is our own careful guess) and some hours: the download, then compiling the
# engine itself once.
REPO=https://github.com/UnrealEngine/UnrealEngine
TAG=5.9.0-release
LICENCE=https://www.unrealengine.com/eula/unreal
TO=${1:-$HOME/UnrealEngine-5.9}
[ -t 0 ] || { echo "Run this yourself, in a terminal: it asks you to accept Epic's licence ($LICENCE)."; exit 2; }
command -v git >/dev/null || { echo "git is not installed"; exit 1; }
[ -e "$TO/Engine/Build/Build.version" ] && { echo "There is an engine in $TO already"; exit 1; }
mkdir -p "$TO" || exit 1
ROOM=$(df -Pk "$TO" | awk 'NR==2 {print int($4 / 1048576)}')
[ "$ROOM" -ge 300 ] || echo "Only $ROOM GB are free there; it may not fit (we guess 300)."
echo "The engine's source: $REPO, version $TAG, into $TO"
echo "Its licence: $LICENCE"
printf 'Have you read it, and do you accept it? Type yes: '
read -r SAID
[ "$SAID" = yes ] || { echo "Nothing was downloaded."; exit 1; }
git clone --depth 1 --branch "$TAG" "$REPO" "$TO" || exit 1
cd "$TO" || exit 1
./Setup.sh || exit 1
./GenerateProjectFiles.sh || exit 1
case "$(uname -s)" in
	Darwin) H=Mac; BUILD=./Engine/Build/BatchFiles/Mac/Build.sh;;
	*) H=Linux; BUILD=./Engine/Build/BatchFiles/Linux/Build.sh;;
esac
# What packing needs: the editor that cooks, and its helpers.
for T in ShaderCompileWorker UnrealPak UnrealEditor; do
	"$BUILD" "$T" "$H" Development -waitmutex || exit 1
done
echo "Ready. Now: UE_ROOT=\"$TO\" sh Tools/build_server.sh"
