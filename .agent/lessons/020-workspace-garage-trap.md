# Lesson 020: The Workspace "Garage" Trap

## The Trap
Running Git commands (like `git remote add` or `git push`) from the user's home directory (`~`) instead of the specific project directory where `.git` was initialized. This leads to the "fatal: not a git repository" error.

## The Solution
When guiding a user or performing automation, **ALWAYS** `cd` to the absolute path of the project root first. Do not assume the current terminal context is correct.

## The Why (Analogy)
You cannot register a car with the DMV if you are standing in your front yard while the car is locked inside the garage. You must be **with the car** (in the directory) to perform any operations on it.
