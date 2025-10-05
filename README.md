# Book Buddy

Add the books you have read, want to read, or just want to find similar books to.

The books you've entered are then matched against users which have read the same books as you and rated them, then we check what their top rated books are, and what books have been read the most of people with similar taste to you.

# In use

Search for and select the titles you have read, want to read:

![Selecting titles to match for](image.png)

You are then shown a results page with the books most commonly rated by users with similar taste to you, and a list for each user with most books in common with you.

![Results page](image-1.png)

# Setup

**REQUIRES ~15 GB of free space**

- Run setup.sh in backend/API/Data, which will download all requires file, format them and import them into a single sqlite database that the backend uses.
