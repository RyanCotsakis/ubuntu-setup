# Ubuntu workstation setup

- Update `setup.sh` and `README.md` together when adding or changing a tool. Document how to verify the installation and how to sign in or launch the tool when applicable.
- Use Ubuntu packages or the upstream project's documented installation method. If a tool requires a community package or client, identify it in the README and link to its source or package listing.
- Make setup safe to rerun. Check for an existing installation, use `sudo` only where needed, and handle any architecture restrictions.
- Run `bash -n setup.sh` and test the changed behavior in isolation where practical. Run the full setup only when the user asks to install the tools on the current machine.
- Leave changes for review and keep credentials and sign-in tokens out of the repository.
