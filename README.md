# Goodreads user matchup

Add your own books or user profile, we will match it against people who have similar taste in books to you and give you some recommendations based on what other books they have rated higly.

# Setup

- Run setup.py script, downloads the CSV files and creates the database

- Download book info json.gz file, unzip and run the following:

```bash
cat goodreads_books.json | jq -r '[((.book_id)|tonumber), ((.ratings_count | select(. != "") // "0")|tonumber), .title] | @csv' > books.csv
```

Then in sqlite:

```sqlite
-- Need to create table first so we get correct column types
CREATE TABLE book(id INT, popularity INT, title TEXT);

.import --csv books.csv book
```
