library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_v2_export is
end entity;

architecture sim of tb_v2_export is
    constant interval : natural := 2048 * 1024;
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal start, assm : std_logic := '0';
    signal tx_en, busy, sync_out : std_logic;
    signal txd : std_logic_vector(1 downto 0);
    signal address : unsigned(9 downto 0);
    signal pcm : std_logic_vector(23 downto 0);
    signal frames_done : boolean := false;
    signal clock_done : boolean := false;
begin
    clk <= not clk after 10 ns;
    tx : entity work.aes50_tx_framer
        port map (clk_i => clk, rst_i => rst, fs48_i => '1', fs96_i => '0', i2s_i => '0',
                  start_i => start, base_i => (others => '0'), assm_i => assm,
                  aux_valid_i => '0', busy_o => busy, frame_o => open, ram_addr_o => address,
                  ram_data_i => pcm, aux_addr_o => open, aux_data_i => (others => '0'),
                  rmii_txd_o => txd, rmii_tx_en_o => tx_en);
    audio : entity work.aes50_clk_audio
        port map (clk_i => clk, rst_i => rst, sys_mode_i => "01", i2s_i => '1',
                  aes_clk_in_i => '0', aes_clk_gen_o => sync_out, assm_self_tgl_o => open,
                  assm_remote_tgl_o => open, wclk_readback_i => '0', mclk_o => open,
                  bclk_o => open, wclk_o => open);

    process (clk) is
    begin
        if rising_edge(clk) then
            pcm <= std_logic_vector(to_unsigned((to_integer(address) * 40503 + 12345) mod 2**24, 24));
        end if;
    end process;

    process is
    begin
        wait for 100 ns;
        rst <= '0';
        wait until falling_edge(clk);
        for frame in 0 to 1 loop
            if frame = 0 then assm <= '1'; else assm <= '0'; end if;
            start <= '1';
            wait until falling_edge(clk);
            start <= '0';
            wait until busy = '0';
            wait until falling_edge(clk);
        end loop;
        wait;
    end process;

    process is
        file frames : text open write_mode is "frames.hex";
        variable record_line : line;
        variable octet : std_logic_vector(7 downto 0);
        variable phase, bytes_seen, frame_count : natural := 0;
    begin
        wait until falling_edge(clk);
        if tx_en = '1' then
            octet(2 * phase + 1 downto 2 * phase) := txd;
            if phase = 3 then
                hwrite(record_line, octet);
                bytes_seen := bytes_seen + 1;
            end if;
            phase := (phase + 1) mod 4;
        elsif bytes_seen /= 0 then
            assert phase = 0 and bytes_seen = 1442 report "wrong frame length" severity failure;
            writeline(frames, record_line);
            bytes_seen := 0;
            frame_count := frame_count + 1;
            if frame_count = 2 then
                frames_done <= true;
                wait;
            end if;
        end if;
    end process;

    process is
        file clock_file : text open write_mode is "sync.bits";
        variable record_line : line;
        variable chunk : string(1 to 1024);
    begin
        wait until rst = '0';
        for block_index in 0 to 2 * interval / 1024 loop
            for offset in chunk'range loop
                wait until falling_edge(clk);
                if sync_out = '1' then chunk(offset) := '1'; else chunk(offset) := '0'; end if;
            end loop;
            write(record_line, chunk);
            writeline(clock_file, record_line);
        end loop;
        clock_done <= true;
        wait;
    end process;

    process is
    begin
        wait until frames_done and clock_done;
        std.env.stop;
        wait;
    end process;
end architecture;
