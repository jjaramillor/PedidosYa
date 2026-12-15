using Npgsql;
namespace Delivery.BuildingBlocks;

public sealed record OutboxStatus(long Pending,long Due,long Retrying,long Exhausted,long OldestPendingSeconds);
public static class OutboxMonitor
{
    public static async Task<OutboxStatus> ReadAsync(NpgsqlDataSource source,CancellationToken ct)
    {
        await using var query=source.CreateCommand("""
            SELECT count(*),count(*) FILTER(WHERE attempts<10 AND next_attempt_at<=clock_timestamp()),
            count(*) FILTER(WHERE attempts BETWEEN 1 AND 9),count(*) FILTER(WHERE attempts>=10),
            COALESCE(GREATEST(0,EXTRACT(EPOCH FROM clock_timestamp()-min(created_at)))::bigint,0)
            FROM platform.outbox WHERE processed_at IS NULL
            """);
        await using var reader=await query.ExecuteReaderAsync(ct);await reader.ReadAsync(ct);
        return new(reader.GetInt64(0),reader.GetInt64(1),reader.GetInt64(2),reader.GetInt64(3),reader.GetInt64(4));
    }
}
