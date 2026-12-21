variable "name" {
  type = string
}

variable "cidr_block" {
  type = string
}

variable "subnets" {
  description = "Public and private subnet CIDRs keyed by availability zone."
  type = map(object({
    public  = string
    private = string
  }))
}

variable "nat_gateway_az" {
  type = string

  validation {
    condition     = var.nat_gateway_az == null || contains(keys(var.subnets), var.nat_gateway_az)
    error_message = "The NAT gateway needs a public subnet in the selected zone."
  }
}
