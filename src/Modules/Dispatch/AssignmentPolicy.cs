using Delivery.BuildingBlocks;
using Delivery.Contracts;

namespace Delivery.Modules.Dispatch;

public sealed record VehicleRule(string Vehicle, int? MaximumOrderUnits, double SpeedKilometersPerHour);
public sealed record AssignmentPolicy(VehicleRule[] Vehicles, double MaximumPickupKilometers, int OfferSeconds = 60)
{
    // Same 20 km pickup radius and 20 km/h estimate already used locally; no cargo limit is inferred.
    public static AssignmentPolicy Default => new([
        new("bicycle", null, 20), new("motorbike", null, 20), new("car", null, 20)
    ], 20);

    public void Validate()
    {
        Guard.Require(OfferSeconds is >= 30 and <= 3600 && double.IsFinite(MaximumPickupKilometers) && MaximumPickupKilometers is >= 0.1 and <= 100
            && Vehicles is { Length: >= 1 and <= 3 }
            && Vehicles.All(rule => rule is not null && rule.Vehicle is "bicycle" or "motorbike" or "car"
                && (rule.MaximumOrderUnits is null or >= 1 and <= 10000)
                && double.IsFinite(rule.SpeedKilometersPerHour) && rule.SpeedKilometersPerHour is >= 1 and <= 130)
            && Vehicles.Select(rule => rule.Vehicle).Distinct(StringComparer.Ordinal).Count() == Vehicles.Length,
            "invalid_assignment_policy", "Indica vehículos únicos, límite de unidades positivo o vacío, velocidad de 1 a 130 km/h, radio de 0,1 a 100 km y oferta de 30 a 3600 segundos.");
    }

    public AssignmentScore? Evaluate(CourierCandidate candidate, OrderView order, DateTimeOffset now)
    {
        var rule = Vehicles.SingleOrDefault(rule => rule.Vehicle == candidate.Vehicle);
        var units = order.Quote.Lines.Sum(line => (long)line.Quantity);
        var distance = Geo.Kilometers(candidate.Location, order.Quote.Branch.Location);
        if (candidate.Capacity < 1 || rule is null || !candidate.Location.IsValid
            || distance > MaximumPickupKilometers || (rule.MaximumOrderUnits is int limit && units > limit)) return null;
        var travel = distance / rule.SpeedKilometersPerHour * 60;
        var preparation = order.State == "ready" ? 0 : Math.Max(0,
            ((order.AcceptedAt ?? now).AddMinutes(order.Quote.Branch.PreparationMinutes) - now).TotalMinutes);
        return new(candidate.Id, Math.Max(travel, preparation), Math.Max(preparation - travel, 0), distance);
    }

    public AssignmentScore[] Rank(IEnumerable<CourierCandidate> candidates, OrderView order, DateTimeOffset now)
        => candidates.Select(candidate => Evaluate(candidate, order, now)).OfType<AssignmentScore>()
            .OrderBy(score => score.PickupInMinutes).ThenBy(score => score.WaitingMinutes)
            .ThenBy(score => score.DistanceKilometers).ThenBy(score => score.CourierId).ToArray();
}

public sealed record AssignmentScore(Guid CourierId, double PickupInMinutes, double WaitingMinutes, double DistanceKilometers);
public sealed record SaveAssignmentPolicy(AssignmentPolicy Policy, string Reason);
