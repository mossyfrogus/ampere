import "../../qml"
import QtQuick
import QtTest

TestCase {
    name: "MediaArtworkFallback"
    visible: true
    when: windowShown
    width: 200
    height: 120

    function test_folderUsesDrawnFallbackWhenProviderHasNoArt() {
        folder.source = "image://missing/folder:Artless/track.flac";
        tryCompare(folder, "fallbackVisible", true);
    }

    function test_emptySourceUsesSemanticFallback() {
        folder.source = "";
        compare(folder.fallbackVisible, true);
    }

    function test_artistLibraryArtUsesRealProviderCircle() {
        artist.source = "image://art/Artists/Kanye/cover.flac";
        compare(artist.resolvedSource.toString(),
                "image://art/round:Artists/Kanye/cover.flac");
        artist.source = "image://art/portrait:012345";
        compare(artist.resolvedSource.toString(),
                "image://art/portrait:012345");
        album.source = "image://art/Albums/808s/cover.flac";
        compare(album.resolvedSource.toString(),
                "image://art/Albums/808s/cover.flac");
    }

    function test_albumDefaultUsesDprAwareHighQualityDecodeTier() {
        album.width = 300;
        album.height = 300;
        verify(album.automaticDecodeSize >= 512);
        verify(album.automaticDecodeSize <= 1536);
    }

    function test_completeCover_data() {
        return [
            {tag: "wide", file: "wide-cover", ratio: 1.5},
            {tag: "tall", file: "tall-cover", ratio: 2/3},
            {tag: "square", file: "square-cover", ratio: 1}
        ];
    }

    function test_completeCover(data) {
        for (var kind of ["album", "song", "folder"]) {
            cover.kind = kind;
            cover.source = Qt.resolvedUrl("fixtures/" + data.file + ".png");
            var image = cover.children[0];
            tryCompare(image, "status", Image.Ready);
            compare(cover.color, "#00000000");
            verify(image.paintedWidth <= cover.width + 0.1);
            verify(image.paintedHeight <= cover.height + 0.1);
            fuzzyCompare(image.paintedWidth / image.paintedHeight, data.ratio, 0.01);
            fuzzyCompare(cover.imageRect.width, image.paintedWidth, 0.01);
            fuzzyCompare(cover.imageRect.height, image.paintedHeight, 0.01);
            fuzzyCompare(cover.imageRect.x + cover.imageRect.width / 2, cover.width / 2, 0.01);
            fuzzyCompare(cover.imageRect.y + cover.imageRect.height / 2, cover.height / 2, 0.01);
            var rendered = grabImage(cover);
            var left = (cover.width - image.paintedWidth) / 2;
            var top = (cover.height - image.paintedHeight) / 2;
            compare(rendered.pixel(Math.round(left + 2), 50), "#ff0000");
            compare(rendered.pixel(Math.round(left + image.paintedWidth - 3), 50), "#0000ff");
            compare(rendered.pixel(50, Math.round(top + 2)), "#ffff00");
            compare(rendered.pixel(50, Math.round(top + image.paintedHeight - 3)), "#ff00ff");
        }
    }

    MediaArtwork {
        id: cover
        z: 10
        width: 100; height: 100
        asynchronousLoading: false
    }

    MediaArtwork {
        id: folder
        width: 44
        height: 44
        kind: "folder"
    }

    MediaArtwork {
        id: artist
        width: 44
        height: 44
        kind: "artist"
    }

    MediaArtwork {
        id: album
        width: 44
        height: 44
        kind: "album"
    }
}
