# ansible-stackit-demo

An Ansible playbook that deploys a simple web application with nginx on Ubuntu 26.04 servers running on STACKIT, secures them with ufw, and verifies the deployment both from inside the server and from the Ansible control host via the public IP.

## Concept

The playbook (`webapp.yml`) runs against two web servers (`web1`, `web2`) and performs these stages:

1. **Packages**: update the system and install `nginx` and `ufw`.
2. **Firewall**: allow the ports listed in `firewall_allowed_ports` (defined in `group_vars`).
3. **Web content**: render `templates/index.html.j2` to `/var/www/webapp/index.html`. The page shows hostname, IP, OS, app version and deployment time, taken from gathered facts.
4. **nginx configuration**: render the site config to `/etc/nginx/sites-available/`, activate it with a symlink in `sites-enabled/`, and remove the default site. Config changes notify the `Reload Nginx` handler.
5. **Service**: ensure nginx is started and enabled.
6. **Verification** (tag `test`):
   - flush pending handlers so nginx runs the current config,
   - check the page from the server itself via its internal IP,
   - check the page from the control host via the public IP (`delegate_to: localhost`),
   - print a confirmation that the whole network path works.

### Project layout

```
ansible-stackit-demo/
├── ansible.cfg            # inject_facts_as_vars = False
├── webapp.yml             # main playbook
├── group_vars/            # firewall_allowed_ports, app_version, ...
    └── webservers.yml     # variables for webserver configuration
└── templates/
    ├── index.html.j2      # web page
    └── nginx.conf.j2      # nginx site configuration
```

### Usage

```bash
# full deployment
ansible-playbook -i <inventory> webapp.yml

# run only the verification checks
ansible-playbook -i <inventory> webapp.yml --tags test
```

The inventory addresses each host by its public IP via `ansible_host`, which the public check reuses.

## Troubleshooting log and improvements

### 1. ufw task failed with `Bad port '22/tcp'`

**Symptom:** the firewall task failed for every item (`22/tcp`, `80/tcp`, `443/tcp`).

**Investigation:** the error output lists the command the module actually ran:

```
ufw allow from any to any port 22/tcp
```

The `ufw` module builds the extended syntax (`from ... to ... port ...`). Running both forms by hand showed that `ufw allow 22/tcp` works, but in the extended syntax `port` accepts only a number or range.

**Fix:** in `group_vars`, the entries of `firewall_allowed_ports` were changed from `"22/tcp"` to `"22"`.

**Note:** without a protocol, ufw opens the port for both TCP and UDP (check with `sudo ufw status verbose`). See *Next steps* for restricting this to TCP.

### 2. Enabling ufw safely

`sudo ufw enable` applies a default-deny policy for incoming traffic immediately. Always confirm that SSH is allowed first (`sudo ufw show added`), otherwise you lock yourself out.

### 3. Test returned 200 but showed the default nginx page

**Symptom:** the check task failed although nginx answered with status 200. The returned content was the stock "Welcome to nginx!" page.

**First hypothesis:** the wrong IP (internal instead of public). This was a red herring: both addresses reach the same nginx, and the `uri` module runs on the managed host, so calling the internal IP is valid.

**Investigation:**
- `nginx -T` showed the correct root `/var/www/webapp`, but `nginx -T` reads the files on disk, not the configuration of the running process.
- The config, symlink and default-removal tasks all reported `ok`, so they had changed in an **earlier** run.
- Those earlier runs failed at the firewall task. A handler notified in a failed run is never executed, so nginx was never reloaded.
- `sudo systemctl reload nginx` made the correct page appear.

**Fix:** added a flush before the checks so handlers always run before testing:

```yaml
    - name: Run pending handlers before testing
      meta: flush_handlers
      tags: [test]
```

**Lesson:** `state: started` only ensures nginx is running; it never reloads. Content files (like `index.html`) do not need a reload, configuration changes do.

### 4. End-to-end check from the control host

An additional check requests the page via the public IP from the control host, which covers STACKIT security groups, ufw and nginx in one test:

- `delegate_to: localhost` runs the request on the control host while variables still refer to the target host,
- the URL uses `ansible_host` (the public IP from the inventory),
- `become: false` avoids sudo on the control host,
- a `timeout` makes a blocked port fail fast instead of hanging,
- a following `debug` task reports `whole network path confirmed`. It needs no `when:` because a failed check stops processing for that host.

Before writing the task, the path was confirmed manually with `curl -s http://<public IP> | grep title`.

### 5. `INJECT_FACTS_AS_VARS` deprecation warnings

**Symptom:** warnings in `webapp.yml` and `templates/index.html.j2` because top-level fact variables (`ansible_<fact>`) will no longer exist in ansible-core 2.24.

**Fix:** all fact references were moved to the `ansible_facts` dictionary:

| Old | New |
|---|---|
| `ansible_default_ipv4.address` | `ansible_facts['default_ipv4']['address']` |
| `ansible_hostname` | `ansible_facts['hostname']` |
| `ansible_distribution` | `ansible_facts['distribution']` |
| `ansible_distribution_version` | `ansible_facts['distribution_version']` |
| `ansible_date_time.iso8601` | `ansible_facts['date_time']['iso8601']` |

Connection and magic variables such as `ansible_host` and `inventory_hostname` are not facts and stay unchanged. Dot notation (`ansible_facts.default_ipv4.address`) is an equally valid, shorter form.

`ansible.cfg` sets `inject_facts_as_vars = False`, so any missed old-style reference fails immediately instead of only warning.

## Next steps

- **Restrict firewall rules to TCP:** use the module's `proto` parameter, or turn `firewall_allowed_ports` into a list of dictionaries (port and protocol) if UDP ports are ever needed.
- **Enable ufw from the playbook:** add a task with `state: enabled` after the rules, so SSH is always allowed before the firewall turns on.
- **Notify on all config changes:** let the symlink and default-removal tasks notify `Reload Nginx` as well.
- **Keep handlers on failure:** consider `force_handlers: true` on the play so notified handlers still run when a later task fails.
- **Clean up manual test rules:** remove ufw rules created by hand (`sudo ufw status numbered`, `sudo ufw delete <n>`) so they do not mask what the playbook does.
