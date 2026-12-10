namespace CityHero.Services;

public static class GeoDistanceCalculator
{
    private const double EarthRadiusMeters = 6_371_000.0;

    /// Computes great-circle distance in meters between two WGS84 coordinates using Haversine.
    public static double CalculateMeters(decimal lat1, decimal lon1, decimal lat2, decimal lon2)
    {
        var dLat = DegreesToRadians((double)(lat2 - lat1));
        var dLon = DegreesToRadians((double)(lon2 - lon1));

        var rLat1 = DegreesToRadians((double)lat1);
        var rLat2 = DegreesToRadians((double)lat2);

        var sinLat = Math.Sin(dLat / 2.0);
        var sinLon = Math.Sin(dLon / 2.0);

        var a = (sinLat * sinLat) + Math.Cos(rLat1) * Math.Cos(rLat2) * (sinLon * sinLon);
        var c = 2.0 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(Math.Max(0.0, 1.0 - a)));

        return EarthRadiusMeters * c;
    }

    private static double DegreesToRadians(double degrees) => degrees * (Math.PI / 180.0);
}
