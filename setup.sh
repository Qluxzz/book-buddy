#!/bin/bash
set -e

DB_FILE="goodreads.db"
GOODREADS_INTERACTIONS_FILE="goodreads_interactions.csv"
GOODREADS_BOOK_ID_MAP_FILE="book_id_map.csv"
GOODREADS_BOOK_INFO_FILE="book_info.csv"
GOODREADS_AUTHOR_FILE="authors.csv"

if [ -f "$DB_FILE" ]; then
    echo "Database file already exists!"
    echo "If you want to setup it again, remove the file and rerun this script"
    exit
fi

if [ ! -f "$GOODREADS_INTERACTIONS_FILE" ]; then
    echo "Goodreads interactions file not found, downloading!"
    wget -O "$GOODREADS_INTERACTIONS_FILE" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_interactions.csv"
fi

if [ ! -f "$GOODREADS_BOOK_ID_MAP_FILE" ]; then
    echo "Goodreads book id map file not found, downloading!"
    wget -O "$GOODREADS_BOOK_ID_MAP_FILE" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/book_id_map.csv"
fi

if [ ! -f "$GOODREADS_BOOK_INFO_FILE" ]; then
    echo "Goodreads book info file not found, downloading!"
    wget -O "goodreads_books.json.gz" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_books.json.gz"
    echo "Decompressing gziped file"
    gzip -d "goodreads_books.json.gz"
    echo "Formatting book info json data to csv file for database import"
    # Ignore books without any authors
    jq -r 'select(.authors | length > 0) | [((.book_id)|tonumber), ((.authors[0].author_id)|tonumber), ((.ratings_count | select(. != "") // "0")|tonumber), .title] | @csv' goodreads_books.json > $GOODREADS_BOOK_INFO_FILE
fi

if [ ! -f "$GOODREADS_AUTHOR_FILE" ]; then
    echo "Goodreads author info file not found, downloading!"
    wget -O "goodreads_authors.json.gz" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_book_authors.json.gz"
    echo "Decompressing gziped file"
    gzip -d "goodreads_authors.json.gz"
    echo "Formatting author info json data to csv file for database import"
    jq -r '[((.author_id)|tonumber), .name] | @csv' goodreads_authors.json > $GOODREADS_AUTHOR_FILE
fi

echo "Creating tables in database"
echo "CREATE TABLE goodreads_interactions(user_id INT, book_id INT, is_read INT, rating INT, is_reviewed INT)" | sqlite3 $DB_FILE
echo "CREATE TABLE book_id_map(book_id_csv INT, book_id INT);" | sqlite3 $DB_FILE
echo "CREATE TABLE books(id INT, author_id INT, popularity INT, title TEXT);" | sqlite3 $DB_FILE
echo "CREATE TABLE authors(id INT, name TEXT);" | sqlite3 $DB_FILE

echo "Importing goodreads interactions data, this might take a while"
echo ".import --csv $GOODREADS_INTERACTIONS_FILE goodreads_interactions" | sqlite3 $DB_FILE

echo "Importing goodreads book id map data, this might take a while"
echo ".import --csv $GOODREADS_BOOK_ID_MAP_FILE book_id_map" | sqlite3 $DB_FILE

echo "Importing goodreads book data, this might take a while"
echo ".import --csv $GOODREADS_BOOK_INFO_FILE books" | sqlite3 $DB_FILE

echo "Importing author data, this might take a while"
echo ".import --csv $GOODREADS_AUTHOR_FILE authors" | sqlite3 $DB_FILE