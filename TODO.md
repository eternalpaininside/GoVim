## Installer / Uninstaller / Updater — Go migration

### Reliability
- [ ] Recovery after SIGKILL or system shutdown
- [ ] Insufficient disk space handling
- [ ] Recovery after interrupted filesystem operations
- [ ] Transactional updates
- [ ] Recovery after failed rollback
- [ ] Filesystem permission errors
- [ ] Cross-filesystem operations
- [ ] Extended symbolic link validation
- [ ] Concurrent operations with different XDG paths
- [ ] Prevent background plugin modifications during backup
- [ ] Ensure consistent backup snapshots

### Backup management
- [ ] Backup integrity verification
- [ ] Backup retention policy
- [ ] Recovery from corrupted backups

### Testing
- [ ] Fault injection tests
- [ ] Integration tests
- [ ] Clean system installation tests
- [ ] macOS and Linux compatibility tests
