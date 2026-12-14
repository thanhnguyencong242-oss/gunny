using System;
using System.Collections.Generic;

public static class BoxIndex
{
    // Build privately. Publish only after the full reload succeeds.
    public static Dictionary<TKey,List<T>> Build<T,TKey>(IEnumerable<T> rows, Func<T,TKey> id, IEqualityComparer<TKey> comparer)
    {
        var result = new Dictionary<TKey,List<T>>(comparer);
        foreach (T row in rows)
        {
            TKey key = id(row);
            List<T> bucket;
            if (!result.TryGetValue(key, out bucket))
            {
                bucket = new List<T>();
                result.Add(key, bucket);
            }
            bucket.Add(row);
        }
        return result;
    }
}
