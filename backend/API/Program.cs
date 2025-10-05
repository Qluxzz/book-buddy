using System.Diagnostics;
using API;
using Microsoft.AspNetCore.Http.Extensions;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.OutputCaching;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddOutputCache();

var app = builder.Build();

app.UseOutputCache();

app.Use(
    async (context, next) =>
    {
        var timer = Stopwatch.StartNew();
        await next(context);
        Console.WriteLine(
            $"Request {context.Request.GetEncodedPathAndQuery()} took {timer.ElapsedMilliseconds} ms"
        );
    }
);

app.MapGet(
    "/api/search",
    [OutputCache(Duration = int.MaxValue)]
    async ([FromQuery] string query) =>
    {
        return Results.Ok(await BookService.SearchForBooks(query));
    }
);

app.MapPost(
    "/api/results",
    [OutputCache(Duration = int.MaxValue)]
    async ([FromBody] HashSet<int> bookIds, ILogger<Program> logger) =>
    {
        var allEditionsBookIds = await BookService.GetAllIdsFromListOfBooks(bookIds);

        var usersWithSameBooks = await BookService.GetUsersWithMatchingBooks(allEditionsBookIds);

        if (usersWithSameBooks.Count == 0)
            return Results.Content("No users found with that book", "html/text");

        var result = await BookService.FindMatchingBooks(usersWithSameBooks, allEditionsBookIds);

        return Results.Ok(result);
    }
);

app.Run();
