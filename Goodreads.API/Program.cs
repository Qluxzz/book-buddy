using System.Diagnostics;
using Goodreads.API;
using Microsoft.AspNetCore.Mvc;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddAntiforgery();

var app = builder.Build();

app.UseAntiforgery();

app.MapGet(
    "/api/search",
    async ([FromQuery] string query) =>
    {
        return Results.Ok(await BookService.SearchByTitle(query));
    }
);

app.MapPost(
    "/api/results",
    async ([FromBody] HashSet<int> bookIds, ILogger<Program> logger) =>
    {
        var timer = Stopwatch.StartNew();

        var usersWithSameBooks = await BookService.GetUsersWithMatchingBooks(bookIds);
        Console.WriteLine($"Finished GetUsersWithMatchingBooks in {timer.ElapsedMilliseconds}ms");

        if (usersWithSameBooks.Count == 0)
            return Results.Content("No users found with that book", "html/text");

        timer.Restart();
        var result = await BookService.GetHighestRatedBooksByUsers(
            [.. usersWithSameBooks.Select(x => x.UserId)],
            bookIds
        );
        Console.WriteLine($"Finished GetHighestRatedBooksByUsers in {timer.ElapsedMilliseconds}ms");

        return Results.Ok(result);
    }
);

app.Run();
