"""Old language keys: Minecraft's own list of removed and renamed keys, applied to a language file.

lang_fix(texts, deprecated) follows Horizon's apply_deprecated (crates/horizon-client-core/src/lang.rs): removed keys go,
then each renamed key moves its text to the new name; when the old key has no text the new one loses its text too.
`deprecated` is assets/minecraft/lang/deprecated.json of the player's own client jar, read while the pack is built.

    python3 tools/pack/lang_fix.py CLIENT.JAR    prints what it changes in en_us.json, as numbers
"""
import json
import sys
import zipfile

LANG = 'assets/minecraft/lang/'


def lang_fix(texts, deprecated):
    """Changes the dict `texts` and returns it."""
    for key in deprecated.get('removed', []):
        texts.pop(key, None)
    for old, new in deprecated.get('renamed', {}).items():
        text = texts.pop(old, None)
        if text is None:
            texts.pop(new, None)
        else:
            texts[new] = text
    return texts


def main():
    with zipfile.ZipFile(sys.argv[1]) as jar:
        before = json.loads(jar.read(LANG + 'en_us.json'))
        old = json.loads(jar.read(LANG + 'deprecated.json'))
    after = lang_fix(dict(before), old)
    print(f"{len(old['removed'])} removed, {len(old['renamed'])} renamed; {len(before)} texts become {len(after)}; "
          f"{sum(after.get(k) != v for k, v in before.items())} old ones gone or changed, "
          f"{sum(k not in before for k in after)} keys new")


if __name__ == '__main__':
    main()
