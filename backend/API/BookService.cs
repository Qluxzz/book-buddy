using Microsoft.Data.Sqlite;

namespace API;

public class BookService
{
    private static readonly string ConnectionString = new SqliteConnectionStringBuilder()
    {
        DataSource = "Data/data_js.db",
        Mode = SqliteOpenMode.ReadOnly,
    }.ToString();

    private static SqliteConnection GetConnection() => new(ConnectionString);

    /// <summary>
    /// For a set of book ids, find the users which have read and rated the books you have read
    /// </summary>
    /// <param name="bookIds"></param>
    /// <returns></returns>
    public static async Task<Dictionary<int, int>> GetUsersWithMatchingBooks(
        HashSet<int> bookIds,
        int amountOfUsers = 5
    )
    {
        if (bookIds.Count == 0)
            return [];

        using var connection = GetConnection();
        await connection.OpenAsync();

        using var command = connection.CreateCommand();
        command.CommandText = $"""
SELECT 
    user_id, 
    COUNT(*) amount
FROM 
    interactions 
WHERE
    book_id IN ({string.Join(",", bookIds)})
GROUP BY
    user_id
ORDER BY 2 DESC 
LIMIT $amountOfUsers;
""";

        command.Parameters.AddWithValue("$amountOfUsers", amountOfUsers);

        using var reader = await command.ExecuteReaderAsync();

        var usersWithSameBooks = new Dictionary<int, int>();
        while (await reader.ReadAsync())
        {
            var userId = reader.GetInt32(0);
            var matchingBooks = reader.GetInt32(1);

            usersWithSameBooks.Add(userId, matchingBooks);
        }

        await connection.CloseAsync();

        return usersWithSameBooks;
    }

    /// <summary>
    /// One book can appear multiple times in the data set,
    /// since each edition of the book is given an unique id.
    /// This method takes an initial list of book ids and
    /// matches on the title and author of the book and returns a new list of all matching ids
    /// </summary>
    /// <param name="bookIds"></param>
    /// <returns>List of all book ids found for title</returns>
    public static async Task<HashSet<int>> GetAllIdsFromListOfBooks(HashSet<int> bookIds)
    {
        using var connection = GetConnection();
        await connection.OpenAsync();

        using var command = connection.CreateCommand();
        command.CommandText = $"""
SELECT DISTINCT
    b.id
FROM books b
INNER JOIN (
    SELECT 
        b.title,
        b.author_id
    FROM 
        books b 
    WHERE b.id IN ({string.Join(",", bookIds)})
) y
    ON b.title = y.title
    AND b.author_id = y.author_id
""";
        using var reader = await command.ExecuteReaderAsync();

        var allBookIds = new HashSet<int>();
        while (await reader.ReadAsync())
        {
            var id = reader.GetInt32(0);

            allBookIds.Add(id);
        }

        await connection.CloseAsync();

        return allBookIds;
    }

    /// <summary>
    /// Returns a list of most common books, and a list of books for each user that has read the same books as you
    /// </summary>
    /// <param name="userIds">The list of ids that have the most books in common with the user's books</param>
    /// <param name="unwantedBooks">The books the user has already read, removes these from the result</param>
    /// <param name="booksPerUser">Limit how many books per user we return</param>
    /// <returns></returns>
    public static async Task<Result?> FindMatchingBooks(
        Dictionary<int, int> usersWithBooksInCommon,
        HashSet<int> unwantedBooks,
        int booksPerUser = 5
    )
    {
        if (usersWithBooksInCommon.Count == 0)
            return null;

        using var connection = GetConnection();
        await connection.OpenAsync();

        using var command = connection.CreateCommand();
        command.CommandText = $"""
WITH filtered_interactions AS (
    SELECT *
    FROM interactions
    WHERE 
        user_id IN ({string.Join(",", usersWithBooksInCommon.Keys)})
        AND book_id NOT IN ({string.Join(",", unwantedBooks)})
)
SELECT
    i.user_id,
    b.id,
    b.title,
    a.name
FROM 
    filtered_interactions i
INNER JOIN
    books b
    ON b.id = i.book_id
INNER JOIN
    authors a
    ON a.id = b.author_id
""";

        Console.WriteLine(command.CommandText);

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

        await connection.CloseAsync();

        return new(
            [
                .. usersHighestRatedBooks
                    .Select(kv => new SimilarUser(
                        kv.Key,
                        [
                            .. kv
                                .Value.OrderBy(_ => Guid.NewGuid())
                                .Take(booksPerUser)
                                .Select(id => books[id]),
                        ],
                        usersWithBooksInCommon[kv.Key]
                    ))
                    .OrderByDescending(x => x.InCommon),
            ],
            mostCommonBooks
        );
    }

    /// <summary>
    /// Search by author or title
    /// </summary>
    /// <param name="needle"></param>
    /// <param name="maxResults"></param>
    /// <returns>A single match per unique combination of title and author</returns>
    public static async Task<List<Book>> SearchForBooks(string needle, int maxResults = 20)
    {
        if (string.IsNullOrWhiteSpace(needle))
            return [];

        using var connection = GetConnection();
        await connection.OpenAsync();

        using var command = connection.CreateCommand();
        command.CommandText = $"""
SELECT 
    MIN(b.id),
    b.title,
    a.name
FROM books b
INNER JOIN authors a
    ON a.id = b.author_id
WHERE b.id IN (
    SELECT rowid FROM books_fts($needle)
)
GROUP BY
    b.title,
    a.name
ORDER BY
    b.popularity DESC
LIMIT $amount;
""";

        command.Parameters.AddWithValue("$needle", needle);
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

    public record Result(List<SimilarUser> SimilarUsers, List<Book> MostCommonBooks);

    public record SimilarUser(int UserId, List<Book> Books, int InCommon);
}
