#!/bin/bash
set -e
shopt -s expand_aliases

alias log='echo $(date +"%Y-%m-%dT%H:%M:%S")'

if [ "$1" = "test" ]; then

    log "Running in testing mode"

    DB_FILE="test/data_js.db"
    INTERACTIONS_FILE="test/interactions.csv"
    BOOK_ID_MAP_FILE="test/book_id_map.csv"
    BOOK_INFO_FILE="test/books_info.csv"
    AUTHOR_FILE="test/authors.csv"

    log "Removing test database if it exists"
    rm -f $DB_FILE

else

    DB_FILE="data_js.db"
    INTERACTIONS_FILE="interactions.csv"
    BOOK_ID_MAP_FILE="book_id_map.csv"
    BOOK_INFO_FILE="books_info.csv"
    AUTHOR_FILE="authors.csv"


    if [ -f "$DB_FILE" ]; then
        log "Database file already exists!"
        log "If you want to setup it again, remove $DB_FILE and rerun this script"
        exit
    fi

    ### FILE DOWNLOAD ###

    if [ ! -f "$INTERACTIONS_FILE" ]; then
        log "Interactions file not found, downloading!"
        wget -O "$INTERACTIONS_FILE" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_interactions.csv"
    fi

    if [ ! -f "$BOOK_ID_MAP_FILE" ]; then
        log "Book id map file not found, downloading!"
        wget -O "$BOOK_ID_MAP_FILE" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/book_id_map.csv"
    fi

    if [ ! -f "$BOOK_INFO_FILE" ]; then
        log "Book info file not found, downloading!"
        wget -O "books.json.gz" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_books.json.gz"
        log "Decompressing gziped file"
        gzip -d "books.json.gz"
        log "Formatting book info json data to csv file for database import"
        # Ignore books without any authors
        jq -r 'select(.authors | length > 0) | [((.book_id)|tonumber), ((.authors[0].author_id)|tonumber), ((.ratings_count | select(. != "") // "0")|tonumber), .title] | @csv' books.json > $BOOK_INFO_FILE
    fi

    if [ ! -f "$AUTHOR_FILE" ]; then
        log "author info file not found, downloading!"
        wget -O "authors.json.gz" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_book_authors.json.gz"
        log "Decompressing gziped file"
        gzip -d "authors.json.gz"
        log "Formatting author info json data to csv file for database import"
        jq -r '[((.author_id)|tonumber), .name] | @csv' authors.json > $AUTHOR_FILE
    fi

fi

### DATABASE ###

log "Initializing database"

log "Importing authors data"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE authors(id INT PRIMARY KEY, name TEXT);'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $AUTHOR_FILE authors"

log "Importing book data"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE books(id INT PRIMARY KEY, author_id INT REFERENCES authors(id), popularity INT, title TEXT);'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $BOOK_INFO_FILE books"

log "Creating full text search table"
sqlite3 $DB_FILE 'CREATE VIRTUAL TABLE books_fts USING fts5(title, author);'
log "Populating full text search table"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' "INSERT INTO books_fts(rowid, title, author) SELECT b.id, b.title, a.name FROM books b INNER JOIN authors a ON a.id = b.author_id;"


# Temporary tables which will be used to remove need for mapping book ids
log "Importing book id map data"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE book_id_map(book_id_csv INT PRIMARY KEY, book_id INT REFERENCES books(id));'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $BOOK_ID_MAP_FILE book_id_map" 2> /dev/null # Ignore expected warnings about missing foreign key

log "Importing interactions data, this will take a while"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE interactions_temp(user_id INT, book_id INT REFERENCES book_id_map(book_id_csv), is_read INT, rating INT, is_reviewed INT);'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $INTERACTIONS_FILE interactions_temp" 2> /dev/null # Ignore expected warnings about missing foreign keys

# Remove need for mapping table by mapping the temp and mapping data together into the table, then removing the temp data
log "Mapping together book_id_map and interactions data so we can skip mapping"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE interactions(book_id INT REFERENCES books(id), user_id INT, PRIMARY KEY (book_id, user_id));'
# We only keep rows with a five star rating, which means we don't need a column for the rating.
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'INSERT INTO interactions (book_id, user_id) SELECT bim.book_id, it.user_id FROM interactions_temp it INNER JOIN book_id_map bim ON bim.book_id_csv = it.book_id WHERE it.rating = 5;'

log "Removing temporary tables"
sqlite3 $DB_FILE 'DROP TABLE book_id_map;' 'DROP TABLE interactions_temp;'


log "Setting up indexes, this will take a while"

# TODO: Add updated indexes for removal of sub 5 star rating

log "Vacuuming database to reduce file size after removal of temp tables"
sqlite3 $DB_FILE "VACUUM;"

log "Analyzing indexes to improve performance"
sqlite3 $DB_FILE "ANALYZE;"

log "Setup is finished and database is ready for use!"
