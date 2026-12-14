#!/bin/sh
# Fetches core/words/dict.db, the SharpBlue dictionary (the file dictws
# serves), which the app ships for the anagram word list and definitions.
# Its words are Collins Scrabble Words, which Collins licenses, so it's kept
# out of git.
#
# Its word list is CSW15, plus words CSW15 dropped from CSW12 that it kept,
# plus the words CSW19 and CSW24 added (added 2026-12-14; the list of them is
# csw19-24-adds.txt beside dict.db).
#
#   tools/fetch-dictionary.sh [ssh host]
set -eu
cd "$(dirname "$0")/.."
host=${1:-ishtar.sharpblue.com.au}

mkdir -p core/words
# Copy a snapshot SQLite takes, not the file itself: a copy taken while
# something's writing to dict.db can come out corrupt.
snapshot=$(ssh "$host" 'f=$(mktemp /tmp/dict.XXXXXX.db) && sqlite3 ~/Source/dictws/db/dict.db ".backup $f" && echo $f')
trap 'ssh "$host" rm -f "$snapshot"' EXIT
scp -q "$host:$snapshot" core/words/dict.db.part
check=$(sqlite3 core/words/dict.db.part 'PRAGMA integrity_check')
[ "$check" = ok ] || { echo "The copy of dict.db is damaged: $check" >&2; exit 1; }
mv core/words/dict.db.part core/words/dict.db
echo "core/words/dict.db: $(sqlite3 core/words/dict.db 'SELECT count(*) FROM words') words."
