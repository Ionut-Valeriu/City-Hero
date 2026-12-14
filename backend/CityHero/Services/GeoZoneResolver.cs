using System.Text.Json;
using CityHero.Data.Entities;

namespace CityHero.Services;

/// <summary>
/// Ray-casting point-in-polygon resolver for administrative coverage zones (e.g. Bucharest Sectors 1-6).
/// Polygons are serialized as JSON arrays of [latitude, longitude] pairs.
/// </summary>
public static class GeoZoneResolver
{
    public static List<double[]> ParsePolygon(string? polygonJson)
    {
        if (string.IsNullOrWhiteSpace(polygonJson))
        {
            return [];
        }

        try
        {
            var points = JsonSerializer.Deserialize<List<double[]>>(polygonJson);
            return points?.Where(p => p.Length >= 2).ToList() ?? [];
        }
        catch
        {
            return [];
        }
    }

    public static bool ContainsPoint(IReadOnlyList<double[]> polygon, double lat, double lon)
    {
        if (polygon.Count < 3)
        {
            return false;
        }

        var inside = false;
        for (int i = 0, j = polygon.Count - 1; i < polygon.Count; j = i++)
        {
            var yi = polygon[i][0];
            var xi = polygon[i][1];
            var yj = polygon[j][0];
            var xj = polygon[j][1];

            var intersects = ((yi > lat) != (yj > lat)) &&
                             (lon < (xj - xi) * (lat - yi) / (yj - yi) + xi);
            if (intersects)
            {
                inside = !inside;
            }
        }

        return inside;
    }

    /// <summary>
    /// Resolves the most specific CoverageZone containing (lat, lon):
    /// prefers non-city-wide zones (e.g. Sector 1..6) over city-wide zones (e.g. BUC_ALL).
    /// </summary>
    public static CoverageZone? ResolveZone(IEnumerable<CoverageZone> zones, decimal latitude, decimal longitude)
    {
        var lat = (double)latitude;
        var lon = (double)longitude;
        var list = zones.ToList();

        foreach (var zone in list.Where(z => !z.IsCityWide).OrderBy(z => z.Id))
        {
            var poly = ParsePolygon(zone.PolygonJson);
            if (ContainsPoint(poly, lat, lon))
            {
                return zone;
            }
        }

        foreach (var zone in list.Where(z => z.IsCityWide).OrderBy(z => z.Id))
        {
            var poly = ParsePolygon(zone.PolygonJson);
            if (ContainsPoint(poly, lat, lon))
            {
                return zone;
            }
        }

        return null;
    }
}
