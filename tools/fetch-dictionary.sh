#!/bin/sh
# Fetches core/words/dict.db, the SharpBlue dictionary, from the lexora repo's
# db/dictionary.db (the copy the release builds use). The app ships it for the
# anagram word list and definitions. Its words are Collins Scrabble Words,
# which Collins licenses, so it's kept out of git.
#
# Its word list is CSW15, plus words CSW15 dropped from CSW12 that it kept,
# plus the words CSW19 and CSW24 added.
#
#   tools/fetch-dictionary.sh [repo]
#
# The repo defaults to hobleyd/lexora on GitHub, over ssh; give a URL or a
# local clone's path to fetch from another. It sets the README's word count to
# match.
set -eu
cd "$(dirname "$0")/.."
repo=${1:-git@github.com:hobleyd/lexora.git}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Only the dictionary, from the newest commit, not the whole history.
git clone -q --depth 1 --filter=blob:none --no-checkout "$repo" "$work/lexora"
git -C "$work/lexora" sparse-checkout set --no-cone /db/dictionary.db
git -C "$work/lexora" checkout -q

mkdir -p core/words
cp "$work/lexora/db/dictionary.db" core/words/dict.db.part
check=$(sqlite3 core/words/dict.db.part 'PRAGMA integrity_check')
[ "$check" = ok ] || { echo "The copy of dict.db is damaged: $check" >&2; exit 1; }
mv core/words/dict.db.part core/words/dict.db
count=$(sqlite3 core/words/dict.db 'SELECT count(*) FROM words')
echo "core/words/dict.db: $count words, from lexora $(git -C "$work/lexora" log -1 --format=%h)."

# Keep the README's "281,582 in all" in step with the word count.
words=$(echo "$count" | perl -pe '1 while s/^(\d+)(\d{3})/$1,$2/')
if ! grep -q "CSW24 added, $words in all" README.md; then
  perl -pi -e "s/(CSW24 added, )[\d,]+( in all)/\${1}$words\$2/" README.md
  if grep -q "CSW24 added, $words in all" README.md; then
    echo "README.md: now says $words words; commit it."
  else
    echo "README.md: couldn't find its word count to set it to $words." >&2
  fi
fi
