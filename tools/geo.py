"""Coordinate conversions for the Tofte local frame.

Local frame (SDD 4.1): x east, z south, metres, origin at the junction of
Vestre Strandvei, Østre Strandvei and Skoledalen. It is a local tangent-plane
approximation around the origin, which is accurate to a few centimetres over
the 900 m play area.

Standard library only.
"""
import math

LAT0 = 59.5415
LON0 = 10.5570

# WGS84 / GRS80 ellipsoid
A = 6378137.0
F = 1 / 298.257222101
E2 = F * (2 - F)

_s = math.sin(math.radians(LAT0))
M0 = A * (1 - E2) / (1 - E2 * _s * _s) ** 1.5      # meridian radius of curvature
N0 = A / math.sqrt(1 - E2 * _s * _s)               # prime vertical radius
M_PER_DEG_LAT = math.radians(1) * M0
M_PER_DEG_LON = math.radians(1) * N0 * math.cos(math.radians(LAT0))


def local_to_wgs84(x, z):
    """(x east, z south) in metres -> (lat, lon) in degrees."""
    return LAT0 - z / M_PER_DEG_LAT, LON0 + x / M_PER_DEG_LON


def wgs84_to_local(lat, lon):
    return (lon - LON0) * M_PER_DEG_LON, (LAT0 - lat) * M_PER_DEG_LAT


# UTM zone 33N (EPSG:25833), Krüger series, sub-millimetre inside the zone
_K0 = 0.9996
_LON_CM = math.radians(15.0)
_N = F / (2 - F)
_AA = A / (1 + _N) * (1 + _N ** 2 / 4 + _N ** 4 / 64)
_ALPHA = (
    _N / 2 - 2 * _N ** 2 / 3 + 5 * _N ** 3 / 16,
    13 * _N ** 2 / 48 - 3 * _N ** 3 / 5,
    61 * _N ** 3 / 240,
)


def wgs84_to_utm33(lat, lon):
    """(lat, lon) in degrees -> (easting, northing) in EPSG:25833."""
    phi = math.radians(lat)
    lam = math.radians(lon) - _LON_CM
    e = math.sqrt(E2)
    t = math.sinh(math.atanh(math.sin(phi)) - e * math.atanh(e * math.sin(phi)))
    xi = math.atan2(t, math.cos(lam))
    eta = math.atanh(math.sin(lam) / math.sqrt(1 + t * t))
    x = xi
    y = eta
    for j, a in enumerate(_ALPHA, start=1):
        x += a * math.sin(2 * j * xi) * math.cosh(2 * j * eta)
        y += a * math.cos(2 * j * xi) * math.sinh(2 * j * eta)
    return 500000.0 + _K0 * _AA * y, _K0 * _AA * x


def local_to_utm33(x, z):
    lat, lon = local_to_wgs84(x, z)
    return wgs84_to_utm33(lat, lon)
