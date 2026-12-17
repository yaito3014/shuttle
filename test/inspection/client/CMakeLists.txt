find_package(Shared REQUIRED)
add_library(client INTERFACE)
add_library(Client::Client ALIAS client)
