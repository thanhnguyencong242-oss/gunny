$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$checksSource = @'
public static class BoxIndexChecks
{
    sealed class Row
    {
        public string Key;
        public Row(string key) { Key = key; }
    }

    static void Compare(Row[] rows, IEqualityComparer<string> comparer)
    {
        var actual = BoxIndex.Build(rows, x => x.Key, comparer);
        var expected = new Dictionary<string, List<Row>>(comparer);
        foreach (var row in rows)
        {
            if (!expected.ContainsKey(row.Key))
                expected.Add(row.Key, rows.Where(x => comparer.Equals(x.Key, row.Key)).ToList());
        }
        if (actual.Count != expected.Count) throw new Exception("Group count changed");
        foreach (var group in expected)
        {
            List<Row> values;
            if (!actual.TryGetValue(group.Key, out values) || values.Count != group.Value.Count)
                throw new Exception("Missing group or duplicate row");
            for (int i = 0; i < values.Count; i++)
                if (!Object.ReferenceEquals(values[i], group.Value[i]))
                    throw new Exception("Row identity or order changed");
        }
    }

    public static int Run()
    {
        Compare(new Row[0], StringComparer.Ordinal);
        var same = new Row("1");
        Compare(new[] { same, new Row("01"), new Row("1"), same }, StringComparer.Ordinal);
        var mixed = new[] { new Row("A"), new Row("b"), new Row("a"), new Row("A") };
        Compare(mixed, StringComparer.Ordinal);
        Compare(mixed, StringComparer.OrdinalIgnoreCase);
        var random = new Random(242);
        var large = Enumerable.Range(0, 2000).Select(_ => new Row(random.Next(100).ToString())).ToArray();
        Compare(large, StringComparer.Ordinal);
        return 5;
    }
}
'@

$indexSource = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'BoxIndex.cs') -Raw
Add-Type -TypeDefinition ("using System.Linq;`n" + $indexSource + "`n" + $checksSource)

"PASS $([BoxIndexChecks]::Run()) grouping cases (synthetic, no game)"
