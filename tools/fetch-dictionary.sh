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
scp -q "$host:Source/dictws/db/dict.db" core/words/dict.db.part
mv core/words/dict.db.part core/words/dict.db
echo "core/words/dict.db: $(sqlite3 core/words/dict.db 'SELECT count(*) FROM words') words."
