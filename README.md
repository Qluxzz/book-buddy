# Book Buddy

Add the books you have read, want to read, or just want to find similar books to.

The books you've entered are then matched against users which have read the same books as you and rated them, then we check what their top rated books are, and what books have been read the most of people with similar taste to you.

# In use

Search for and select the titles you have read, want to read:

![Selecting titles to match for](image.png)

You are then shown a results page with the books most commonly rated by users with similar taste to you, and a list for each user with most books in common with you.

![Results page](image-1.png)

# Development

## Setup

**REQUIRES ~15 GB of free space**

- Run setup.sh, which will download all requires file, format them and import them into a single sqlite database that is used to create the final json files seen in the data folder

The project consists of three parts:

- The worker written in Elm (src/Worker.elm) with bindings to javascript in elm-worker.js
- The main UI defined in src/Main.elm
- The index.html file which connects all the message passing between the worker and the main UI.

The basic flow is:

1. The worker is initialized and starts loading the book data (books and similar books)
2. When the worker has loaded and deserialized all data, it sends a loaded through a port which is passed to the UI app
3. The UI app now shows the loaded state and fetches data using ports from the worker, which is responsible for search results and the results data

A worker is used since the data we need to load is in total around ~110 MB and this caused a noticeable delay in the UI since the decoding of the JSON data is done on the main thread.

The similar books file is currently calculated using the following SQlite query:

```sql

INSERT OR REPLACE INTO book_similarities (book_id, similar_book_id, rank)
WITH user_overlap AS (
    SELECT
        i.book_id AS base_book_id,
        i.user_id,
        COUNT(*) AS in_common,
        COUNT(DISTINCT all_i.book_id) AS total_books
    FROM interactions i
    JOIN interactions all_i ON i.user_id = all_i.user_id
    GROUP BY i.book_id, i.user_id
    HAVING in_common >= 1
),
top_users AS (
    SELECT
        base_book_id,
        user_id,
        CAST(in_common AS FLOAT) / total_books AS similarity
    FROM user_overlap
),
ranked AS (
    SELECT
        tu.base_book_id AS book_id,
        b.id AS similar_book_id,
        ROW_NUMBER() OVER (
            PARTITION BY tu.base_book_id
            ORDER BY SUM(tu.similarity) DESC
        ) AS rank
    FROM interactions i
    JOIN top_users tu ON i.user_id = tu.user_id
    JOIN books b ON b.id = i.book_id
    WHERE b.id != tu.base_book_id
      AND (SELECT COUNT(*) FROM interactions ii WHERE ii.book_id = b.id) < 500
    GROUP BY tu.base_book_id, b.id
)
SELECT book_id, similar_book_id, rank
FROM ranked
WHERE rank <= 20;
```

Currently two files are distributed, the minimized book info and a mapping table for similar books, computed using the query above.

## Running the app

```sh
npm install
npm run dev      # start the Vite dev server
npm test         # run the Elm tests
npm run review   # run elm-review
npm run build    # build a minified app into dist/
```

## Keeping this repo up to date with the template

This repo was made from [elm-template](https://github.com/Qluxzz/elm-template). The `upstream` remote is already added.

```sh
git fetch upstream
git config rerere.enabled true    # remembers conflict resolutions between merge

# Only the first merge needs --allow-unrelated-histories
git merge upstream/main --allow-unrelated-histories
```

After the first merge, update with `git merge upstream/main`.
