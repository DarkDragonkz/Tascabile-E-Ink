#!/usr/bin/env bash
# Controllo prima del tag: scripts/check_release.sh X.Y.Z
# Si ferma (uscita 1, messaggio «FERMO: …») se il commit di versione è incompleto o se il
# tag esiste già, in locale o sul remoto. Nato dall'incidente del tag v0.37.4 (commit con un
# solo file, release fermata dalla CI). Non crea né sposta tag: lo fa chi pubblica, dopo.
set -u
V="${1:?uso: scripts/check_release.sh X.Y.Z}"
cd "$(git rev-parse --show-toplevel)" || exit 1
fail() { echo "FERMO: $*"; exit 1; }
[[ "$V" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || fail "versione non valida: $V"
[ -z "$(git status --porcelain)" ] || fail "albero di lavoro non pulito (git status)"
[ "$(git log -1 --format=%s)" = "Tascabile $V" ] || fail "l'ultimo commit non è «Tascabile $V»"
files="$(git show --name-only --format= HEAD)"
for f in tascabile.koplugin/tascabile/core/context.lua CHANGELOG.md README.md docs/TEST.md docs/development/CHECKPOINT.md; do
  printf '%s\n' "$files" | grep -qx "$f" || fail "il commit di versione non contiene $f"
done
# anchored, with the dots of the version escaped (not a regex wildcard)
Vre="${V//./\\.}"
grep -q "^Context\.VERSION = \"$Vre\"\$" tascabile.koplugin/tascabile/core/context.lua || fail "Context.VERSION diversa da $V"
grep -q "^## \[$Vre\]" CHANGELOG.md || fail "CHANGELOG senza la sezione [$V]"
grep -q "^> \*\*Stato: v$Vre\*\*" README.md || fail "README: «Stato» non dice v$V"
git rev-parse -q --verify "refs/tags/v$V" >/dev/null && fail "il tag v$V esiste già in locale"
remote="$(git ls-remote --tags origin "refs/tags/v$V")" || fail "remoto non raggiungibile (git ls-remote)"
[ -z "$remote" ] || fail "il tag v$V esiste già sul remoto"
# asks the remote itself (not the local origin/main, which may be old)
branch="$(git rev-parse --abbrev-ref HEAD)"
head_remote="$(git ls-remote origin "refs/heads/$branch")" || fail "remoto non raggiungibile (git ls-remote)"
[ "${head_remote%%[[:space:]]*}" = "$(git rev-parse HEAD)" ] || fail "il commit non è in cima a $branch sul remoto (git push prima del tag)"
echo "OK: v$V pronta per il tag ($(printf '%s\n' "$files" | wc -l) file nel commit di versione)"
