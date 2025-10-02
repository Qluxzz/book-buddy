using System.Diagnostics;
using System.Text;
using Microsoft.AspNetCore.Antiforgery;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.Sqlite;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddAntiforgery();

var app = builder.Build();

app.UseAntiforgery();

using var connection = new SqliteConnection("Data Source=../goodreads.db");
await connection.OpenAsync();

app.MapGet(
    "/api/search",
    async ([FromQuery] string query) =>
    {
        return Results.Ok(await SearchByTitle(query));
    }
);

app.MapGet(
    "/",
    (HttpContext context, IAntiforgery antiforgery) =>
    {
        var token = antiforgery.GetAndStoreTokens(context);
        var html = $"""
            <html>
                <head>
                <script src="https://cdn.jsdelivr.net/npm/htmx.org@2.0.7/dist/htmx.min.js"></script>
                </head>
                <body>
               <form action="/results" method="POST" enctype="multipart/form-data">
                   <input name="{token.FormFieldName}" 
                                    type="hidden" value="{token.RequestToken}" />
                   <label for="bookIds">Enter goodread book ids</label>
                   <textarea id="bookIds" name="bookIds"></textarea>
                   <input type="submit" />
               </form>
            </body></html>
        """;
        return Results.Content(html, "text/html");
    }
);

app.MapPost(
    "/results",
    async ([FromForm] Search search, ILogger<Program> logger) =>
    {
        var timer = Stopwatch.StartNew();

        var usersWithSameBooks = await GetUsersWithMatchingBooks(search.BookIds);
        Console.WriteLine($"Finished GetUsersWithMatchingBooks in {timer.ElapsedMilliseconds}ms");

        if (usersWithSameBooks.Count == 0)
            return Results.Content("No users found with that book", "html/text");

        timer.Restart();
        var usersHighestRatedBooks = await GetHighestRatedBooksByUsers(
            [.. usersWithSameBooks.Select(x => x.UserId)]
        );
        Console.WriteLine($"Finished GetHighestRatedBooksByUsers in {timer.ElapsedMilliseconds}ms");

        var builder = new StringBuilder();
        builder.AppendLine("<ul>");
        foreach (var user in usersWithSameBooks)
        {
            builder.AppendLine("<li>");
            builder.AppendLine(
                $"{user.UserId} had {user.MatchingBooks} in common with you!<br />Here are some of their favorites:"
            );
            builder.AppendLine("<ul>");
            foreach (var book in usersHighestRatedBooks[user.UserId])
            {
                builder.AppendLine(
                    @$"<li><a href=""https://www.goodreads.com/book/show/{book}"" target=""_blank"">{book}</a></li>"
                );
            }
            builder.AppendLine("</ul>");
            builder.Append("</li>");
        }

        builder.AppendLine("</ul>");

        return Results.Content(builder.ToString(), "text/html");
    }
);

app.Run();

await connection.CloseAsync();

// HELPER METHODS

async Task<List<(int UserId, int MatchingBooks)>> GetUsersWithMatchingBooks(HashSet<int> bookIds)
{
    if (bookIds.Count == 0)
        return [];

    using var command = connection.CreateCommand();
    command.CommandText = $"""
SELECT 
    * 
FROM (
    SELECT 
        user_id, 
        COUNT(*) amount,
        RANK() OVER (ORDER BY COUNT(*) DESC) AS rnk
    FROM 
        goodreads_interactions 
    WHERE 
        book_id IN (
            SELECT 
                book_id_csv 
            FROM 
                book_id_map 
            WHERE 
                book_id IN ({string.Join(",", bookIds.Select(x => $"'{x}'"))})
        )
        AND rating > 3
    GROUP BY 
        user_id 
) x
WHERE x.rnk = 1
ORDER BY 2 DESC 
LIMIT 20;
""";

    Console.WriteLine(command.CommandText);

    using var reader = await command.ExecuteReaderAsync();

    var usersWithSameBooks = new List<(int, int)>();
    while (await reader.ReadAsync())
    {
        var userId = reader.GetInt32(0);
        var matchingBooks = reader.GetInt32(1);

        usersWithSameBooks.Add((userId, matchingBooks));
    }

    return usersWithSameBooks;
}

async Task<Dictionary<int, HashSet<int>>> GetHighestRatedBooksByUsers(
    HashSet<int> userIds,
    int booksPerUser = 5
)
{
    if (userIds.Count == 0)
        return [];

    using var command = connection.CreateCommand();
    command.CommandText = $"""
SELECT user_id, book_id FROM (
    SELECT
        gi.user_id,
        bim.book_id,
        ROW_NUMBER() OVER (
            PARTITION BY gi.user_id
            ORDER BY gi.user_id
        ) count
    FROM 
        goodreads_interactions gi
    INNER JOIN
        book_id_map bim 
        ON bim.book_id_csv = gi.book_id 
    WHERE 
        gi.user_id IN ({string.Join(",", userIds.Select(x => $"'{x}'"))})
        AND gi.rating = 5
    ORDER BY RANDOM()
) X
WHERE x.count <= $amount
""";

    command.Parameters.AddWithValue("$amount", booksPerUser);

    using var reader = await command.ExecuteReaderAsync();

    var usersHighestRatedBooks = new Dictionary<int, HashSet<int>>();
    while (await reader.ReadAsync())
    {
        var userId = reader.GetInt32(0);
        var bookId = reader.GetInt32(1);

        if (!usersHighestRatedBooks.TryGetValue(userId, out var list))
            usersHighestRatedBooks.Add(userId, [bookId]);
        else
            list.Add(bookId);
    }

    return usersHighestRatedBooks;
}

async Task<List<SearchResult>> SearchByTitle(string needle, int maxResults = 20)
{
    if (string.IsNullOrWhiteSpace(needle))
        return [];

    using var command = connection.CreateCommand();
    command.CommandText = $"""
SELECT id, title FROM book WHERE book.title LIKE $title ORDER BY popularity DESC LIMIT $amount
""";

    command.Parameters.AddWithValue("$title", $"%{needle}%");
    command.Parameters.AddWithValue("$amount", maxResults);

    using var reader = await command.ExecuteReaderAsync();

    var matches = new List<SearchResult>();
    while (await reader.ReadAsync())
    {
        var bookId = reader.GetInt32(0);
        var bookTitle = reader.GetString(1);

        matches.Add(new(bookId, bookTitle));
    }

    return matches;
}

// TYPES

record Search
{
    public HashSet<int> BookIds;

    public Search(string bookIds)
    {
        BookIds =
        [
            .. bookIds
                .Split(',', '.', ' ')
                .Select(x => x.Trim())
                .Where(x => !string.IsNullOrWhiteSpace(x))
                .Select(int.Parse),
        ];
    }
}

record SearchResult(int BookId, string Title);
