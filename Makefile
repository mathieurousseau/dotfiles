.PHONY: update-ub-mode update-envrc-template install-software

# Install users/default/software/<os>.txt + users/$USER/software/<os>.txt (pacman/paru or brew).
install-software:
	./install-software.sh

ENVRC_TEMPLATE := users/envrc_template

# Keep the private-envrc template in sync with the real secret files: keys found in
# private/users/*/envrc are listed as empty exports; keys that disappear move to the
# bottom section, commented out (kept for reference until dropped by hand).
update-envrc-template:
	@test -f $(ENVRC_TEMPLATE) || touch $(ENVRC_TEMPLATE)
	@awk 'FNR==NR { if (match($$0, /^export ([A-Za-z_][A-Za-z0-9_]*)=/, m)) keys[m[1]] = 1; next } \
	match($$0, /^export ([A-Za-z_][A-Za-z0-9_]*)=/, m) { tmpl[m[1]] = 1; next } \
	match($$0, /^# export ([A-Za-z_][A-Za-z0-9_]*)=/, m) { tmpl[m[1]] = 1 } \
	END { \
		n = asorti(keys, sk); \
		print "# Template for private/users/<username>/envrc - copy it there and fill in the values."; \
		print "# Maintained by: make update-envrc-template (keys gathered from private/users/*/envrc)"; \
		for (i = 1; i <= n; i++) print "export " sk[i] "="; \
		r = 0; \
		for (k in tmpl) if (!(k in keys)) rk[++r] = k; \
		if (r) { \
			asort(rk); \
			print ""; \
			print "# --- keys no longer present in any private envrc (kept for reference) ---"; \
			for (i = 1; i <= r; i++) print "# export " rk[i] "="; \
		} \
	}' private/users/*/envrc $(ENVRC_TEMPLATE) > $(ENVRC_TEMPLATE).new && mv $(ENVRC_TEMPLATE).new $(ENVRC_TEMPLATE)

# Pull upstream unclebob/ub-mode changes into the vendored skill (remote: ub-mode).
update-ub-mode:
	git fetch ub-mode
	git merge -X subtree=.claude/skills/ub-mode ub-mode/master
