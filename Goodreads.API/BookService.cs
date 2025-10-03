using Microsoft.Data.Sqlite;

namespace Goodreads.API;

public class BookService
{
    public static async Task<List<(int UserId, int MatchingBooks)>> GetUsersWithMatchingBooks(
        HashSet<int> bookIds
    )
    {
        if (bookIds.Count == 0)
            return [];

        using var connection = new SqliteConnection("Data Source=../goodreads.db");
        await connection.OpenAsync();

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
                book_id IN ({string.Join(",", bookIds.Select(x => $"{x}"))})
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

        await connection.CloseAsync();

        return usersWithSameBooks;
    }

    public static async Task<Result?> GetHighestRatedBooksByUsers(
        HashSet<int> userIds,
        HashSet<int> unwantedBooks,
        int booksPerUser = 5
    )
    {
        if (userIds.Count == 0)
            return null;

        using var connection = new SqliteConnection("Data Source=../goodreads.db");
        await connection.OpenAsync();

        using var command = connection.CreateCommand();
        command.CommandText = $"""
SELECT
    gi.user_id,
    bim.book_id,
    b.title,
    a.name
FROM 
    goodreads_interactions gi
INNER JOIN
    book_id_map bim 
    ON bim.book_id_csv = gi.book_id
INNER JOIN
    books b
    ON b.id = bim.book_id
INNER JOIN
    authors a
    ON a.id = b.author_id
WHERE
    -- Remove books the user entered, they have already read these
    bim.book_id NOT IN ({string.Join(",", unwantedBooks.Select(x => $"{x}"))})
    AND gi.user_id IN ({string.Join(",", userIds.Select(x => $"{x}"))})
    AND gi.rating = 5
""";

        using var reader = await command.ExecuteReaderAsync();

        var usersHighestRatedBooks = new Dictionary<int, List<int>>();

        var books = new Dictionary<int, Book>();

        while (await reader.ReadAsync())
        {
            var userId = reader.GetInt32(0);
            var bookId = reader.GetInt32(1);
            var bookTitle = reader.GetString(2);
            var author = reader.GetString(3);

            books.TryAdd(bookId, new(bookId, bookTitle, author));

            if (!usersHighestRatedBooks.TryGetValue(userId, out var list))
                usersHighestRatedBooks.Add(userId, [bookId]);
            else
                list.Add(bookId);
        }

        var mostCommonBooks = usersHighestRatedBooks
            .SelectMany(kv => kv.Value)
            .CountBy(id => id)
            .OrderByDescending(x => x.Value)
            .Take(booksPerUser)
            .Select(kv => books[kv.Key])
            .ToList();

        Console.WriteLine(System.Text.Json.JsonSerializer.Serialize(mostCommonBooks));

        await connection.CloseAsync();

        return new(
            usersHighestRatedBooks.ToDictionary(
                kv => kv.Key,
                kv =>
                    kv.Value.OrderBy(_ => Guid.NewGuid())
                        .Take(booksPerUser)
                        .Select(id => books[id])
                        .ToList()
            ),
            mostCommonBooks
        );
    }

    public static async Task<List<Book>> SearchByTitle(string needle, int maxResults = 20)
    {
        if (string.IsNullOrWhiteSpace(needle))
            return [];

        using var connection = new SqliteConnection("Data Source=../goodreads.db");
        await connection.OpenAsync();

        using var command = connection.CreateCommand();
        command.CommandText = $"""
SELECT 
    b.id, 
    b.title,
    a.name
FROM 
    books b
    INNER JOIN authors a
        ON a.id = b.author_id
WHERE 
    title LIKE $title 
ORDER BY 
    popularity DESC 
LIMIT 
    $amount
""";

        command.Parameters.AddWithValue("$title", $"%{needle}%");
        command.Parameters.AddWithValue("$amount", maxResults);

        using var reader = await command.ExecuteReaderAsync();

        var matches = new List<Book>();
        while (await reader.ReadAsync())
        {
            var bookId = reader.GetInt32(0);
            var bookTitle = reader.GetString(1);
            var author = reader.GetString(2);

            matches.Add(new(bookId, bookTitle, author));
        }

        await connection.CloseAsync();

        return matches;
    }

    public record Book(int Id, string Title, string Author);

    public record Result(Dictionary<int, List<Book>> UserBooks, List<Book> MostCommonBooks);
}
