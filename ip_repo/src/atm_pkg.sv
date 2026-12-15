`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Package Name: atm_pkg
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Package defining global parameters and metadata struct types for the AXI Traffic Manager
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

package atm_pkg;
    parameter int ID_W          = 6;
    parameter int ADDR_W        = 32;
    parameter int DATA_W        = 64;
    parameter int AXIL_ADDR_W   = 12;
    parameter int N_INGRESS     = 3;
    parameter int CNT_W         = 32;
    parameter int LAT_W         = 32;
    
    //Write Address Metadata
    typedef struct packed{
        logic [1:0] src_port;
        logic [ID_W-1:0] id;
        logic [ADDR_W-1:0] addr;
        logic [7:0] len;
        logic [2:0] size;
        logic [1:0] burst;
        logic [3:0] qos_in;
    }aw_req_t;
    
    //Read Address Metadata
    typedef struct packed{
        logic [1:0]         src_port;
        logic [ID_W-1:0]    id;
        logic [ADDR_W-1:0]  addr;
        logic [7:0]         len;
        logic [2:0]         size;
        logic [1:0]         burst;
        logic [3:0]         qos_in;
    } ar_req_t;

endpackage : atm_pkg
