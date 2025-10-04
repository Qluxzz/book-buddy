#!/bin/bash
set -e
shopt -s expand_aliases

alias log='echo $(date +"%Y-%m-%dT%H:%M:%S")'

if [ "$1" = "test" ]; then

    log "Running in testing mode"

    DB_FILE="test/goodreads.db"
    GOODREADS_INTERACTIONS_FILE="test/goodreads_interactions.csv"
    GOODREADS_BOOK_ID_MAP_FILE="test/book_id_map.csv"
    GOODREADS_BOOK_INFO_FILE="test/books_info.csv"
    GOODREADS_AUTHOR_FILE="test/authors.csv"

    log "Removing test database if it exists"
    rm -f $DB_FILE

else

    DB_FILE="goodreads.db"
    GOODREADS_INTERACTIONS_FILE="goodreads_interactions.csv"
    GOODREADS_BOOK_ID_MAP_FILE="book_id_map.csv"
    GOODREADS_BOOK_INFO_FILE="books_info.csv"
    GOODREADS_AUTHOR_FILE="authors.csv"


    if [ -f "$DB_FILE" ]; then
        log "Database file already exists!"
        log "If you want to setup it again, remove $DB_FILE and rerun this script"
        exit
    fi

    ### FILE DOWNLOAD ###

    if [ ! -f "$GOODREADS_INTERACTIONS_FILE" ]; then
        log "Goodreads interactions file not found, downloading!"
        wget -O "$GOODREADS_INTERACTIONS_FILE" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_interactions.csv"
    fi

    if [ ! -f "$GOODREADS_BOOK_ID_MAP_FILE" ]; then
        log "Goodreads book id map file not found, downloading!"
        wget -O "$GOODREADS_BOOK_ID_MAP_FILE" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/book_id_map.csv"
    fi

    if [ ! -f "$GOODREADS_BOOK_INFO_FILE" ]; then
        log "Goodreads book info file not found, downloading!"
        wget -O "goodreads_books.json.gz" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_books.json.gz"
        log "Decompressing gziped file"
        gzip -d "goodreads_books.json.gz"
        log "Formatting book info json data to csv file for database import"
        # Ignore books without any authors
        jq -r 'select(.authors | length > 0) | [((.book_id)|tonumber), ((.authors[0].author_id)|tonumber), ((.ratings_count | select(. != "") // "0")|tonumber), .title] | @csv' goodreads_books.json > $GOODREADS_BOOK_INFO_FILE
    fi

    if [ ! -f "$GOODREADS_AUTHOR_FILE" ]; then
        log "Goodreads author info file not found, downloading!"
        wget -O "goodreads_authors.json.gz" "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_book_authors.json.gz"
        log "Decompressing gziped file"
        gzip -d "goodreads_authors.json.gz"
        log "Formatting author info json data to csv file for database import"
        jq -r '[((.author_id)|tonumber), .name] | @csv' goodreads_authors.json > $GOODREADS_AUTHOR_FILE
    fi

fi

### DATABASE ###

log "Initializing database"

log "Importing authors data"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE authors(id INT PRIMARY KEY, name TEXT);'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $GOODREADS_AUTHOR_FILE authors"

log "Importing book data"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE books(id INT PRIMARY KEY, author_id INT REFERENCES authors(id), popularity INT, title TEXT);'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $GOODREADS_BOOK_INFO_FILE books"

log "Creating full text search table"
sqlite3 $DB_FILE 'CREATE VIRTUAL TABLE books_fts USING fts5(title, author);'
log "Populating full text search table"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' "INSERT INTO books_fts(rowid, title, author) SELECT b.id, b.title, a.name FROM books b INNER JOIN authors a ON a.id = b.author_id;"


# Temporary tables which will be used to remove need for mapping book ids
log "Importing book id map data"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE book_id_map(book_id_csv INT PRIMARY KEY, book_id INT REFERENCES books(id));'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $GOODREADS_BOOK_ID_MAP_FILE book_id_map" 2> /dev/null # Ignore expected warnings about missing foreign key

log "Importing goodreads interactions data, this will take a while"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE goodreads_interactions_temp(user_id INT, book_id INT REFERENCES book_id_map(book_id_csv), is_read INT, rating INT, is_reviewed INT);'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' ".import --csv $GOODREADS_INTERACTIONS_FILE goodreads_interactions_temp" 2> /dev/null # Ignore expected warnings about missing foreign keys

# Remove need for mapping table by mapping the temp and mapping data together into the table, then removing the temp data
log "Mapping together book_id_map and goodreads_interactions data so we can skip mapping"
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'CREATE TABLE goodreads_interactions(user_id INT, book_id INT REFERENCES books(id), rating INT);'
sqlite3 $DB_FILE 'PRAGMA foreign_keys=ON;' 'INSERT INTO goodreads_interactions (user_id, book_id, rating) SELECT git.user_id, bim.book_id, git.rating FROM goodreads_interactions_temp git INNER JOIN book_id_map bim ON bim.book_id_csv = git.book_id;'

log "Removing temporary tables"
sqlite3 $DB_FILE 'DROP TABLE book_id_map;' 'DROP TABLE goodreads_interactions_temp;'


log "Setting up indexes, this will take a while"

# goodreads_interactions
sqlite3 $DB_FILE "CREATE INDEX idx_gi_bookid_rating_userid ON goodreads_interactions(book_id, rating, user_id);"
sqlite3 $DB_FILE "CREATE INDEX idx_gi_userid_rating_bookid ON goodreads_interactions(user_id, rating, book_id);"

# books
sqlite3 $DB_FILE "CREATE INDEX idx_books_id ON books(id);"
sqlite3 $DB_FILE "CREATE INDEX idx_books_title_author ON books(title, author_id);"
sqlite3 $DB_FILE "CREATE INDEX idx_books_authorid ON books(author_id);"

# authors
sqlite3 $DB_FILE "CREATE INDEX idx_authors_id ON authors(id);"

log "Vacuuming database to reduce file size after removal of temp tables"
sqlite3 $DB_FILE "VACUUM;"

log "Analyzing indexes to improve performance"
sqlite3 $DB_FILE "ANALYZE;"

log "Setup is finished and database is ready for use!"
