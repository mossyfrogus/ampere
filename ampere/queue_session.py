"""Durable occurrence identity and finite playback plans, independent of MPD.

Daemon IDs identify commands, not selections. A session retains every selected
occurrence and each prepared mode order even while only a window is published.
Callers stage a copy and commit it only after a verified queue transaction.
"""
from __future__ import annotations

from collections import defaultdict, deque
from copy import deepcopy
import random


class QueueSession:
    BUFFER = 50
    REFILL_AT = 20

    def __init__(self, files=()):
        self.entries = {}
        self.source = []
        self.orders = {}
        self.consumed = set()
        self.removed = set()
        self.materialized = []
        self.daemon_ids = []
        self.mode = 'off'
        self.serial = 0
        self.revision = 0
        self.pass_number = 0
        self.settings_revision = 0
        self.repeat = False
        self.single = False
        for file in files:
            self.source.append(self.add(file))

    def add(self, file, smart=False):
        key = str(self.serial)
        self.serial += 1
        self.entries[key] = {'file': str(file), 'smart': bool(smart)}
        return key

    def clone(self):
        return self.from_record(self.to_record())

    def order(self, mode=None):
        mode = mode or self.mode
        return self.source if mode == 'off' else self.orders.get(mode, self.source)

    def remaining(self, mode=None):
        return [key for key in self.order(mode)
                if key not in self.consumed and key not in self.removed]

    def files(self, keys):
        return tuple(self.entries[key]['file'] for key in keys)

    def observe(self, position):
        """A playing occurrence and its predecessors cannot reappear on toggle."""
        if position < 0:
            return False
        before = len(self.consumed)
        self.consumed.update(self.materialized[:position + 1])
        return len(self.consumed) != before

    def adopt(self, queue, smart_ids=()):
        """Map an initial verified snapshot by occurrence, including duplicates."""
        available = defaultdict(deque)
        for key in self.source:
            available[self.entries[key]['file']].append(key)
        self.materialized = []
        smart_ids = set(map(str, smart_ids))
        for song in queue:
            file = str(song.get('file', ''))
            smart = str(song.get('id')) in smart_ids
            key = (available[file].popleft() if available[file] and not smart
                   else self.add(file, smart))
            if not smart and key not in self.source:
                self.source.append(key)
            self.materialized.append(key)
        self.bind(queue)

    def bind(self, queue):
        if self.files(self.materialized) != tuple(str(s.get('file', '')) for s in queue):
            raise ValueError('Queue does not match the committed occurrence plan')
        self.daemon_ids = [str(song.get('id', '')) for song in queue]

    def capture_order(self, mode, files):
        """Translate planner output to identities without collapsing duplicates."""
        available = defaultdict(deque)
        for key in self.remaining('off'):
            available[self.entries[key]['file']].append(key)
        order = []
        for file in files:
            file = str(file)
            if available[file]:
                key = available[file].popleft()
            elif mode == 'smart':
                # Explicitly removed recommendations remain excluded on refresh.
                if any(self.entries[k]['file'] == file and self.entries[k]['smart']
                       for k in self.removed):
                    continue
                key = self.add(file, True)
            else:
                continue
            order.append(key)
        # Normal retains its existing dislike/version eligibility policy; the
        # complete source remains available to Off. Smart protects originals.
        if mode == 'smart':
            included = set(order)
            order.extend(key for key in self.remaining('off') if key not in included)
        self.orders[mode] = order
        self.mode = mode
        self.revision += 1

    def window(self, position, *, append=False, limit=None):
        limit = self.BUFFER if limit is None else limit
        prefix = self.materialized[:max(0, position + 1)]
        upcoming = self.remaining()
        if append:
            present = set(self.materialized)
            slots = max(0, limit - max(0, len(self.materialized) - position - 1))
            additions = [key for key in upcoming if key not in present][:slots]
            self.materialized.extend(additions)
            return additions
        selected = upcoming[:limit]
        self.materialized = prefix + selected
        return selected

    def remove_daemon(self, ids):
        ids = set(map(str, ids))
        self.removed.update(key for key, daemon in zip(self.materialized, self.daemon_ids)
                            if daemon in ids)
        self.materialized = [key for key, daemon in zip(self.materialized, self.daemon_ids)
                             if daemon not in ids]
        self.daemon_ids = [daemon for daemon in self.daemon_ids if daemon not in ids]
        self.revision += 1

    def append(self, files):
        keys = [self.add(file) for file in files]
        self.source.extend(keys)
        for order in self.orders.values():
            order.extend(keys)
        self.revision += 1
        return keys

    def fresh_pass(self, shuffle=random.shuffle):
        eligible = list(self.orders.get('standard', self.source))
        self.consumed.clear()
        self.orders.clear()
        self.materialized = []
        self.daemon_ids = []
        self.pass_number += 1
        self.revision += 1
        if self.mode in ('standard', 'smart'):
            order = [key for key in eligible if key not in self.removed]
            shuffle(order)
            self.orders['standard'] = order

    def to_record(self):
        return {key: sorted(value) if isinstance(value, set) else
                {k: list(v) for k, v in value.items()} if key == 'orders' else
                value.copy() if isinstance(value, (dict, list)) else value
                for key, value in self.__dict__.items()}

    @classmethod
    def from_record(cls, record):
        session = cls()
        if not isinstance(record, dict) or set(record) != set(session.__dict__):
            raise ValueError('Invalid queue session')
        if not isinstance(record['orders'], dict):
            raise ValueError('Invalid saved mode orders')
        session.__dict__.update({key: {k: list(v) for k, v in value.items()} if key == 'orders'
                                 else value.copy() if isinstance(value, (dict, list)) else value
                                 for key, value in record.items()})
        if (not isinstance(session.entries, dict) or session.mode not in ('off', 'standard', 'smart')
                or not isinstance(session.orders, dict)):
            raise ValueError('Invalid queue session')
        for key, entry in session.entries.items():
            if not isinstance(key, str) or not isinstance(entry, dict) or not isinstance(entry.get('file'), str) or not entry['file'] or type(entry.get('smart')) is not bool:
                raise ValueError('Invalid occurrence')
        for keys in (session.source, session.materialized, session.consumed, session.removed, *session.orders.values()):
            if not isinstance(keys, list) or any(key not in session.entries for key in keys) or len(set(keys)) != len(keys):
                raise ValueError('Invalid occurrence references')
        if (not isinstance(session.daemon_ids, list)
                or any(not isinstance(value, str) for value in session.daemon_ids)
                or type(session.repeat) is not bool or type(session.single) is not bool):
            raise ValueError('Invalid daemon binding or repeat options')
        # A staged publication has no new daemon IDs until it is verified.
        for number in (session.serial, session.revision, session.pass_number, session.settings_revision):
            if type(number) is not int or number < 0:
                raise ValueError('Invalid revision')
        if session.entries and session.serial <= max(int(key) for key in session.entries):
            raise ValueError('Invalid occurrence serial')
        session.consumed = set(session.consumed)
        session.removed = set(session.removed)
        return session
