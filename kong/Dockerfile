# Use the official Kong image as a base
FROM kong:2.8.1

# Switch to root user to install packages
USER root

# Update package lists and install gettext, which provides envsubst
RUN apk update && apk add --no-cache gettext

# Switch back to the default kong user
USER kong
