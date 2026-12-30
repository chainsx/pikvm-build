#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C
cd /locked
# Validate both the bytes and the signer before using package metadata. Keep the
# two trust roots separate; pacman also checks signatures again at installation.
awk '{print $4 "  repo/" $3 "/" $5}' arch-packages.lock | sha256sum --quiet -c -
gpg --batch --dearmor -o pikvm.gpg pikvm.asc
gpg --batch --dearmor -o arch.gpg /usr/share/pacman/keyrings/archlinuxarm.gpg
rm -f /var/lib/pacman/sync/*
for repo in core extra alarm aur pikvm; do
  db=/var/lib/pacman/sync/$repo.db
  if [[ ! -d repo/$repo ]]; then
    bsdtar -czf "$db" -T /dev/null
    continue
  fi
  key=/locked/arch.gpg
  if [[ $repo == pikvm ]]; then key=/locked/pikvm.gpg; fi
  files=()
  while read -r _ _ source _ filename; do
    [[ $repo == "$source" ]] || continue
    file=/locked/repo/$repo/$filename
    if ! gpgv --keyring "$key" "$file.sig" "$file" 2> /tmp/verify.log; then
      echo "Invalid signature: $file" >&2
      cat /tmp/verify.log >&2
      exit 1
    fi
    files+=("$file")
  done < arch-packages.lock
  repo-add -q --include-sigs "$db.tar.gz" "${files[@]}"
  rm -f /var/lib/pacman/sync/"$repo".files*
done
rm -f /tmp/verify.log
cp /etc/pacman.d/mirrorlist mirrorlist
echo 'Server = file:///locked/repo/$repo' > /etc/pacman.d/mirrorlist
sed -i -e 's/^CheckSpace/#!!!CheckSpace/' -e 's/^#DisableSandbox/DisableSandbox/' /etc/pacman.conf
# Check package identity, version, origin and digest against the archives, not
# just their filenames. Expose the PiKVM repo only to this query and the OS.
cp /etc/pacman.conf check.conf
printf '\n[pikvm]\nServer = file:///locked/repo/pikvm\n' >> check.conf
mapfile -t names < <(cut -d' ' -f1 arch-packages.lock)
pacman --config check.conf -Sp --print-format '%n %v %r %h %f' "${names[@]}" \
  | sort | diff -u arch-packages.lock -
pacman-key --init
pacman-key --populate archlinuxarm
mkdir -p /etc/pacman.d/hooks
ln -s /dev/null /etc/pacman.d/hooks/30-systemd-tmpfiles.hook
ln -s /dev/null /etc/pacman.d/hooks/90-mkinitcpio-install.hook
pacman --noconfirm --ask=4 -Su
rm -rf /var/cache/pacman/pkg/*
