using System.Diagnostics;
using API;
using Microsoft.AspNetCore.Http.Extensions;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.OutputCaching;
using Microsoft.AspNetCore.ResponseCompression;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddCors();

builder.Services.AddOutputCache(options =>
{
    options.MaximumBodySize = long.MaxValue;
    options.SizeLimit = long.MaxValue;
});

var app = builder.Build();

app.UseCors(builder => builder.AllowAnyOrigin().AllowAnyMethod().AllowAnyHeader());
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

app.MapGet(
    "/api/db",
    [OutputCache(Duration = int.MaxValue)]
    (HttpResponse response, CancellationToken token) =>
    {
        response.Headers.CacheControl = "public, max-age=31536000, immutable"; // 1 year
        response.Headers.ETag = new("\"0\"");
        response.Headers.ContentEncoding = "gzip";

        return Results.File(
            File.OpenRead("Data/data_js.db.gz"),
            "application/octet-stream",
            entityTag: new("\"0\"")
        );
    }
);

app.MapPost(
    "/api/results",
    [OutputCache(Duration = int.MaxValue)]
    async ([FromBody] HashSet<int> bookIds, ILogger<Program> logger) =>
    {
        var timer = Stopwatch.StartNew();
        var allEditionsBookIds = await BookService.GetAllIdsFromListOfBooks(bookIds);
        Console.WriteLine($"GetAllIdsFromListOfBooks took {timer.ElapsedMilliseconds} ms");

        timer.Restart();
        var usersWithSameBooks = await BookService.GetUsersWithMatchingBooks(allEditionsBookIds);
        Console.WriteLine($"GetUsersWithMatchingBooks took {timer.ElapsedMilliseconds} ms");

        if (usersWithSameBooks.Count == 0)
            return Results.Content("No users found with that book", "html/text");

        timer.Restart();
        var result = await BookService.FindMatchingBooks(usersWithSameBooks, allEditionsBookIds);
        Console.WriteLine($"FindMatchingBooks took {timer.ElapsedMilliseconds} ms");

        return Results.Ok(result);
    }
);

app.Run();
