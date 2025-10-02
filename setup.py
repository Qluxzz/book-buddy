import sqlite3
import subprocess
import logging
import os
from urllib.request import urlretrieve

logging.basicConfig(
    format="%(asctime)s %(levelname)-8s %(message)s",
    level=logging.INFO,
    datefmt="%Y-%m-%d %H:%M:%S",
)

DB_FILE = "goodreads-test.db"
GOODREADS_INTERACTIONS_FILE = "goodreads_interactions.csv"
GOODREADS_BOOK_ID_MAP_FILE = "book_id_map.csv"


def main():
    if os.path.exists(DB_FILE):
        logging.error(
            f"The database file {DB_FILE} already exists! Remove it and rerun this if you want to setup the database again"
        )
        return

    if not os.path.exists(GOODREADS_INTERACTIONS_FILE):
        logging.info("Goodreads interactions csv not found. Downloading")
        urlretrieve(
            "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/goodreads_interactions.csv",
            GOODREADS_INTERACTIONS_FILE,
        )

    if not os.path.exists(GOODREADS_BOOK_ID_MAP_FILE):
        logging.info("Goodreads book id map file not found. Downloading")
        urlretrieve(
            "https://mcauleylab.ucsd.edu/public_datasets/gdrive/goodreads/book_id_map.csv",
            GOODREADS_BOOK_ID_MAP_FILE,
        )

    logging.info("Importing goodreads csv data to database, this might take some time")
    subprocess.run(
        [
            "sqlite3",
            "goodreads-test.db",
            ".import --csv goodreads_interactions.csv goodreads_interactions",
        ]
    )
    logging.info("Importing book maping table to database")
    subprocess.run(
        [
            "sqlite3",
            "goodreads-test.db",
            ".import --csv book_id_map.csv book_id_map",
        ]
    )
    logging.info("Import complete, setting up indexes")

    con = sqlite3.connect("goodreads-test.db")
    con.execute(
        "CREATE INDEX idx_gi_book_read_user ON goodreads_interactions(book_id, rating > 3, user_id);"
    )
    con.execute(
        "CREATE INDEX idx_gi_user_rating ON goodreads_interactions(user_id, rating DESC);"
    )
    con.execute("CREATE INDEX idx_bim_book_csv ON book_id_map(book_id_csv);")

    logging.info("Index setup complete, database is ready for use now!")


if __name__ == "__main__":
    main()
