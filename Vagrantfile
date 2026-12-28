# Mini HPC cluster: one head node and one compute node running SLURM.
#   vagrant up              build both nodes (head-node first, then cn1)
#   vagrant ssh head-node   log in as the admin user
#   vagrant halt            shut both nodes down
#
# The box can be changed without editing this file, for example:
#   $env:HPC_BOX = "bento/ubuntu-26.04"; vagrant up      (PowerShell)

BOX           = ENV.fetch("HPC_BOX", "bento/ubuntu-24.04")
SLURM_VERSION = ENV.fetch("SLURM_VERSION", "26.05.6")

NODES = {
  "head-node" => { ip: "192.168.56.10", cpus: 2, memory: 3072, script: "scripts/head.sh" },
  "cn1"       => { ip: "192.168.56.11", cpus: 2, memory: 1536, script: "scripts/compute.sh" },
}

Vagrant.configure("2") do |config|
  config.vm.box = BOX
  config.vm.box_check_update = false

  NODES.each do |name, node|
    config.vm.define name do |machine|
      machine.vm.hostname = name
      machine.vm.network "private_network", ip: node[:ip]

      machine.vm.provider "virtualbox" do |vb|
        vb.name   = "vagrant-#{name}"   # avoids clashing with the hand-built VMs
        vb.cpus   = node[:cpus]
        vb.memory = node[:memory]
        vb.gui    = false
      end

      env = { "SLURM_VERSION" => SLURM_VERSION }
      machine.vm.provision "common", type: "shell", path: "scripts/common.sh", env: env
      machine.vm.provision "role",   type: "shell", path: node[:script],      env: env
    end
  end
end
