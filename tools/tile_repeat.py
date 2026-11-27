# Usage: python3 tools/tile_repeat.py <diff texture> <metres> <second_look> (needs /tmp/tile/wear.png: MapKit.wear_noise() saved as PNG).
# Tile-to-tile correlation of the wall's albedo along a 12-tile wall: 1.0 = a pure repeat.
import sys, numpy as np
from PIL import Image
tex = np.asarray(Image.open(sys.argv[1]).convert('L')).astype(float)/255
wear = np.asarray(Image.open('/tmp/tile/wear.png').convert('L')).astype(float)/255
def samp(img, u, v):
    h, w = img.shape
    x = (np.mod(u, 1.0) * w).astype(int) % w; y = (np.mod(v, 1.0) * h).astype(int) % h
    return img[y, x]
metres = float(sys.argv[2]); wear_m = 11.0; look = float(sys.argv[3])
N = 64; tiles = 12
u = np.arange(tiles * N) / N            # uv in tiles along the wall
vv = np.linspace(0.0, 1.0, N, endpoint=False)
U, V = np.meshgrid(u, vv)
a = samp(tex, U, V)
if look > 0:
    u2 = (0.8 * U - 0.6 * V) * 0.73 + 0.37; v2 = (0.6 * U + 0.8 * V) * 0.73 + 0.61
    b = samp(tex, u2, v2)
    m = samp(wear, U * metres / (wear_m * 0.6) + 0.52, V * metres / (wear_m * 0.6) + 0.11)
    m = np.clip((m - 0.35) / 0.3, 0, 1); m = m * m * (3 - 2 * m)
    a = a + (b - a) * m * look
cs = [np.corrcoef(a[:, k*N:(k+1)*N].ravel(), a[:, (k+1)*N:(k+2)*N].ravel())[0, 1] for k in range(tiles - 1)]
print("mean tile-to-tile correlation %.3f (min %.3f)" % (np.mean(cs), np.min(cs)))
