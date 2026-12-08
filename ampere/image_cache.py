"""Thread-safe, byte-bounded retention of decoded artwork across page visits."""
from collections import OrderedDict
from threading import Lock


class ImageCache:
    def __init__(self, max_bytes=256 * 1024 * 1024):
        self.max_bytes = max_bytes
        self.used_bytes = 0
        self._entries = OrderedDict()
        self._lock = Lock()

    def get(self, key):
        with self._lock:
            entry = self._entries.get(key)
            if entry is None:
                return None
            self._entries.move_to_end(key)
            return entry[0], entry[1]

    def put(self, key, image, original_size):
        cost = image.sizeInBytes()
        if image.isNull() or cost > self.max_bytes:
            return
        with self._lock:
            old = self._entries.pop(key, None)
            if old:
                self.used_bytes -= old[2]
            while self._entries and self.used_bytes + cost > self.max_bytes:
                _, entry = self._entries.popitem(last=False)
                self.used_bytes -= entry[2]
            # Qt image copies share pixels until modified; retain our own wrapper.
            self._entries[key] = (type(image)(image),
                                  type(original_size)(original_size), cost)
            self.used_bytes += cost
