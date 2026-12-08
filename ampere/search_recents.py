"""Bounded chosen-media history for Search, independent of query text."""
from collections.abc import Mapping

LIMIT = 20


def clean_recent_searches(values):
    if not isinstance(values, (list, tuple)):
        return []
    result, seen = [], set()
    for raw in values:
        if not isinstance(raw, Mapping):
            continue
        kind = raw.get('kind')
        if kind not in ('song', 'artist'):
            continue
        fields = ('file', 'title', 'artist', 'album') if kind == 'song' else ('name', 'path', 'cover')
        item = {'kind': kind}
        item.update({key: str(raw.get(key) or '').strip()[:4096] for key in fields})
        identity = item['file'] if kind == 'song' else item['name'].casefold()
        key = (kind, identity)
        if not identity or key in seen:
            continue
        seen.add(key)
        result.append(item)
        if len(result) == LIMIT:
            break
    return result
