#!/bin/zsh -f

emulate -L zsh
setopt err_exit no_unset pipe_fail
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH

root=${0:A:h:h}
tagger="$root/Scripts/sequential-tag"
scratch=$(mktemp -d /private/tmp/sequential-tag-test.XXXXXX)
trap 'rm -rf -- "$scratch"' EXIT

home="$scratch/home"
tmp="$scratch/tmp"
folder="$scratch/folder"
item="$folder/quote \" and ' name"
tag="tag \" and ' name"
metadata="$scratch/metadata.plist"
tagplist="$scratch/tag.plist"
output="$scratch/output"
expected="$scratch/expected"

mkdir "$home" "$tmp" "$folder"
touch "$item"
plutil -create xml1 "$metadata"
plutil -insert Tags -xml "<array><string>$tag"$'\n6'"</string></array>" "$metadata"
plutil -extract Tags xml1 -expect array -o "$tagplist" "$metadata"
plutil -convert binary1 "$tagplist"
xattr -wx com.apple.metadata:_kMDItemUserTags "$(xxd -p "$tagplist" | tr -d '\n')" "$item"

HOME="$home" TMPDIR="$tmp" "$tagger" -s -p -- "$tag" "$folder" > "$output"
links="$home/Library/Caches/com.SequentialX.Sequential/Tags/$tag (${folder:t})"
print -rn -- "item:$item"$'\0'"folder:$links"$'\0' > "$expected"
cmp -s "$expected" "$output" || { print -u2 "unexpected -s -p output"; exit 1; }
[[ -L "$links/${item:t}" ]] || { print -u2 "missing generated link"; exit 1; }

find "$links" -mindepth 1 -maxdepth 1 -type l -delete
rmdir "$links"
rmdir "$home/Library/Caches/com.SequentialX.Sequential/Tags"
external="$scratch/external"
mkdir "$external"
ln -s "$item" "$external/sentinel"
ln -s "$external" "$home/Library/Caches/com.SequentialX.Sequential/Tags"
if HOME="$home" TMPDIR="$tmp" "$tagger" -s -n -- "$tag" "$folder" >/dev/null 2>&1; then
	print -u2 "accepted a symbolic link in the generated cache tree"
	exit 1
fi
[[ -L "$external/sentinel" ]] || { print -u2 "cache symlink test deleted an external link"; exit 1; }

rm "$home/Library/Caches/com.SequentialX.Sequential/Tags"
mkdir "$home/Library/Caches/com.SequentialX.Sequential/Tags"
ln -s "$external" "$links"
if HOME="$home" TMPDIR="$tmp" "$tagger" -s -n -- "$tag" "$folder" >/dev/null 2>&1; then
	print -u2 "accepted a symbolic link for the generated result"
	exit 1
fi
[[ -L "$external/sentinel" ]] || { print -u2 "result symlink test deleted an external link"; exit 1; }

rm "$links"
rmdir "$home/Library/Caches/com.SequentialX.Sequential/Tags"
rmdir "$home/Library/Caches/com.SequentialX.Sequential"
ln -s "$external" "$home/Library/Caches/com.SequentialX.Sequential"
if HOME="$home" TMPDIR="$tmp" "$tagger" -s -n -- "$tag" "$folder" >/dev/null 2>&1; then
	print -u2 "accepted a symbolic link in the generated cache root"
	exit 1
fi
[[ -L "$external/sentinel" ]] || { print -u2 "cache-root symlink test deleted an external link"; exit 1; }

print "TaggedFiles: PASS"
