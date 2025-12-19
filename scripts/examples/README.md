# SQL Setup Files

This directory contains the SQL initialization scripts for the database setup. The files are executed in a specific order to ensure proper database initialization.

## Main Files

- `init.sql`: Main entry point that orchestrates the execution of all SQL setup files in the correct order.

## Component Files

1. `init_roles.sql`: Defines database roles and users
   - Creates necessary database roles
   - Sets up role hierarchies and inheritance

2. `init_functions.sql`: Contains database functions
   - Defines custom PostgreSQL functions
   - Sets up any necessary stored procedures

3. `init_permissions.sql`: Configures access control
   - Sets up role permissions
   - Configures grants for tables, sequences, and functions

## Usage

The initialization scripts can be run in two ways:
1. Directly using the main `init.sql` script which will include all other scripts
2. Placing the `init.sql` in the `docker-entrypoint-initdb.d` directory for automatic execution when using Docker

## Version Control

These SQL files are version controlled in Git. When making changes:
1. Create a backup if needed
2. Make your changes in the appropriate file
3. Test the changes
4. Commit to Git with a descriptive message
