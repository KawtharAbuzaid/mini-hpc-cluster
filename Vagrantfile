# Mini HPC cluster: one controller (ctl) and one compute node (cn1) running SLURM.
#   vagrant up          build both nodes (ctl first, then cn1)
#   vagrant ssh ctl     log in as the admin user
#   vagrant halt        shut both nodes down

BOX                 = ENV.fetch("HPC_BOX", "bento/ubuntu-24.04")
SLURM_VERSION       = ENV.fetch("SLURM_VERSION", "26.05.6")
APPTAINER_VERSION   = ENV.fetch("APPTAINER_VERSION", "1.6.1")
RESEARCHER_PASSWORD = ENV.fetch("RESEARCHER_PASSWORD", "hpc-demo-2026")

# cn1 needs more than the RealMemory=1700 set in configs/slurm.conf.
NODES = {
  "ctl" => { ip: "192.168.56.10", cpus: 2, memory: 3072, script: "scripts/ctl.sh" },
  "cn1" => { ip: "192.168.56.11", cpus: 2, memory: 2048, script: "scripts/cn1.sh" },
}

Vagrant.configure("2") do |config|
  config.vm.box = BOX
  config.vm.box_check_update = false

  NODES.each do |name, node|
    config.vm.define name do |machine|
      machine.vm.hostname = name
      machine.vm.network "private_network", ip: node[:ip]

      machine.vm.provider "virtualbox" do |vb|
        vb.name   = "mini-hpc-#{name}"
        vb.cpus   = node[:cpus]
        vb.memory = node[:memory]
        vb.gui    = false
      end

      env = {
        "SLURM_VERSION"       => SLURM_VERSION,
        "APPTAINER_VERSION"   => APPTAINER_VERSION,
        "RESEARCHER_PASSWORD" => RESEARCHER_PASSWORD,
      }
      machine.vm.provision "common", type: "shell", path: "scripts/common.sh", env: env
      machine.vm.provision "role",   type: "shell", path: node[:script],      env: env
    end
  end
end
