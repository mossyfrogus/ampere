import unittest
from unittest.mock import patch
from PySide6.QtCore import QSize
from PySide6.QtGui import QImage
from ampere.image_cache import ImageCache
from ampere.artprovider import ArtProvider


def raster(side):
    image = QImage(side, side, QImage.Format.Format_ARGB32)
    image.fill(0xff123456)
    return image


class ImageCacheTests(unittest.TestCase):
    def test_lru_respects_byte_limit_and_recent_use(self):
        cache = ImageCache(32)
        for name in ('a', 'b'):
            cache.put(name, raster(2), QSize(20, 20))
        cache.get('a')
        cache.put('c', raster(2), QSize(20, 20))
        self.assertIsNone(cache.get('b'))
        self.assertIsNotNone(cache.get('a'))
        self.assertEqual(cache.used_bytes, 32)
        cache.put('oversize', raster(4), QSize(4, 4))
        self.assertIsNone(cache.get('oversize'))
        self.assertEqual(cache.used_bytes, 32)

    def test_provider_reuses_decode_and_invalidates_source_or_size(self):
        provider = ArtProvider()
        def decode(image_id, original, requested):
            original.setWidth(1200)
            original.setHeight(1200)
            return raster(2)
        with patch('ampere.artprovider._cache_key', return_value='v1') as fingerprint, patch.object(provider, '_request_image_locked', side_effect=decode) as decoder:
            original = QSize()
            provider.requestImage('test.flac', original, QSize(512, 512))
            result = provider.requestImage('test.flac', original, QSize(512, 512))
            self.assertEqual(decoder.call_count, 1)
            self.assertEqual(original, QSize(1200, 1200))
            result.fill(0)
            self.assertNotEqual(provider.requestImage('test.flac', None, QSize(512, 512)).pixel(0, 0), 0)
            provider.requestImage('test.flac', None, QSize(1024, 1024))
            fingerprint.return_value = 'v2'
            provider.requestImage('test.flac', None, QSize(512, 512))
            self.assertEqual(decoder.call_count, 3)
