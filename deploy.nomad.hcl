variable "image" {
  type = string
}

variable "hostname" {
  type = string
}

variable "container_port" {
  type    = number
  default = 80
}

job "pomodoro" {
  datacenters = ["home"]
  type        = "service"

  group "web" {
    count          = 1
    shutdown_delay = "5s"

    network {
      port "http" {
        to = var.container_port
      }
    }

    service {
      name     = "pomodoro"
      port     = "http"
      provider = "consul"

      tags = [
        "urlprefix-${var.hostname}/"
      ]

      check {
        type     = "http"
        path     = "/"
        interval = "15s"
        timeout  = "3s"
      }
    }

    update {
      max_parallel     = 1
      min_healthy_time = "10s"
      healthy_deadline = "3m"
      auto_revert      = true
    }

    task "app" {
      driver = "docker"

      config {
        image = var.image
        ports = ["http"]
      }

      resources {
        cpu    = 100
        memory = 128
      }
    }
  }
}
